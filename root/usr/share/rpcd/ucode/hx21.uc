// hx21-panel — rpcd ucode backend
// SPDX-License-Identifier: MIT
//
// Tek ubus nesnesi: "hx21". İşlem odaklı API (GL.iNet/oui yaklaşımı):
// tarayıcı UCI alanlarıyla uğraşmaz; her yöntem doğrular, yazar, commit eder
// ve ilgili servisi arka planda yeniden yükler.
//
// Bağımlılıklar yalnızca: rpcd-mod-ucode, ucode-mod-fs, ucode-mod-uci,
// ucode-mod-ubus. LuCI gerekmez.

'use strict';

import { readfile, writefile, popen, lsdir, access, stat, glob, unlink, mkdir, readlink, chmod } from 'fs';
import { cursor } from 'uci';
import { connect } from 'ubus';
// uloop modülü (ucode-mod-uloop) her kurulumda olmayabilir: yoksa eklenti yine yüklenir,
// uzun komutlar senkron çalışır. Statik import başarısız olsaydı tüm panel çökerdi.
let uproc = null;
try { uproc = require('uloop').process; } catch (e) { uproc = null; }

const VERSION = '2.3.0';
const RB_DIR = '/tmp/hx21-rollback';
const RB_SECS = 90;

// ───────────────────────── yardımcılar ─────────────────────────

function rd(path) {
	let s = readfile(path);
	return (s == null) ? null : trim(s);
}

function rdint(path) {
	let s = rd(path);
	return (s == null || s == '') ? null : int(s);
}

function q(s) {
	return "'" + replace('' + s, "'", "'\\''") + "'";
}

function sh(cmd) {
	let p = popen(cmd + ' 2>/dev/null', 'r');
	if (!p) return '';
	let out = p.read('all');
	p.close();
	return out ?? '';
}

// Arka planda çalıştır: yanıt tarayıcıya gittikten sonra servisler yeniden yüklensin.
function bg(cmd) {
	system(`( sleep 1; ${cmd} ) >/dev/null 2>&1 &`);
}

function err(msg) {
	return { error: msg };
}

function bool(v) {
	return (v === true || v === 1 || v === '1' || v === 'true' || v === 'on' || v === 'yes');
}

function lines(s) {
	return filter(split(s ?? '', '\n'), l => length(l) > 0);
}

let _ubus = null;
function ub() {
	if (!_ubus) _ubus = connect();
	return _ubus;
}

function ucall(obj, method, args) {
	let r = ub().call(obj, method, args ?? {});
	return r;
}

// iwinfo nesnesini rpcd'nin KENDİSİ sunar (rpcd-mod-iwinfo). Bu eklenti de rpcd
// içinde çalıştığından senkron ub().call('iwinfo', …) rpcd'yi kendi kendini
// beklerken kilitler. Bu yüzden iwinfo çağrıları asenkron yapılır: istek
// req.defer() ile açık tutulur, sonuçlar gelince req.reply() ile yanıtlanır.
// Uzun süren komutlar (ping, traceroute, servis yeniden başlatma, yedek) rpcd'yi
// bloklamasın: rpcd tek iş parçacıklıdır; senkron çalışırsa o süre boyunca panel
// de LuCI de yanıt veremez. Komut uloop.process ile arka planda koşar, bitince
// istek yanıtlanır. (OpenWrt busybox'ında "timeout" komutu varsayılan olarak yok.)
let _job = 0;
function sh_async(req, cmd, done) {
	let f = sprintf('/tmp/hx21-job.%d.%d', time(), ++_job);
	let d = req.defer();
	// env açıkça verilir: boş bırakılınca alt süreç PATH'i kaybediyor
	let env = { PATH: getenv('PATH') ?? '/usr/sbin:/usr/bin:/sbin:/bin', HOME: '/root', LANG: 'C' };
	let p = uproc ? uproc('/bin/sh', ['-c', `( ${cmd} ) >${f} 2>&1`], env, function(code) {
		let out = readfile(f) ?? '';
		unlink(f);
		let r;
		try { r = done(out, code); } catch (e) { r = { error: 'İşlem sonucu okunamadı: ' + e }; }
		req.reply(r);
	}) : null;
	if (!p) {
		// uloop.process kullanılamıyorsa (beklenmez) senkron yedek yol
		let out = sh(cmd);
		req.reply(done(out, 0));
	}
	return d;
}

function iwinfo_async(req, calls, done) {
	let out = [];
	let idx = 0;
	let finish = function() {
		let r;
		try { r = done(out); } catch (e) { r = { error: 'iwinfo yanıtı işlenemedi: ' + e }; }
		req.reply(r);
	};
	let next;
	next = function() {
		if (idx >= length(calls)) return finish();
		let i = idx++;
		let c = calls[i];
		let d = ub().defer('iwinfo', c[0], c[1], function(rc, data) {
			out[i] = (rc == 0) ? data : null;
			next();
		});
		if (!d) { out[i] = null; next(); }
	};
	let deferred = req.defer();
	next();
	return deferred;
}

function enc_desc(e) {
	if (!e || !e.enabled) return 'Açık (şifresiz)';
	if (e.wpa && length(e.wpa)) {
		let auth = map(e.authentication ?? [], x => uc(x));
		return 'WPA' + join('/', map(e.wpa, v => v == 1 ? '' : '' + v)) +
		       (length(auth) ? ' ' + join('/', auth) : '') +
		       (length(e.ciphers ?? []) ? ' (' + join(', ', map(e.ciphers, x => uc(x))) + ')' : '');
	}
	return 'WEP';
}

function uci_() {
	// Her çağrıda yeni cursor: eski önbellek yüzünden "kaydettim ama değişmedi"
	// hatalarını önler.
	return cursor();
}

// Doğrulayıcılar
const RE_IP4  = /^(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])(\.(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])){3}$/;
const RE_MAC  = /^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$/;
const RE_HOST = /^[A-Za-z0-9]([A-Za-z0-9.:-]{0,252})$/;
const RE_NAME = /^[A-Za-z0-9_][A-Za-z0-9_.-]{0,62}$/;
const RE_HOSTNAME = /^[A-Za-z0-9]([A-Za-z0-9-]{0,62})$/;
const RE_TIME = /^([01][0-9]|2[0-3]):[0-5][0-9]$/;
const RE_TZ   = /^[A-Za-z0-9<>+,.:\/_-]{1,64}$/;
const RE_ZONE = /^[A-Za-z0-9+_\/-]{1,64}$/;
const RE_PORTS = /^[0-9]{1,5}(-[0-9]{1,5})?$/;

function is_ip4(s)  { return type(s) == 'string' && match(s, RE_IP4) != null; }
function is_mac(s)  { return type(s) == 'string' && match(s, RE_MAC) != null; }
function is_host(s) { return type(s) == 'string' && match(s, RE_HOST) != null && index(s, '..') < 0; }

function mask_ok(m) {
	if (!is_ip4(m)) return false;
	let n = 0;
	for (let o in split(m, '.')) n = n * 256 + int(o);
	let inv = 0xffffffff - n;
	return n != 0 && ((inv + 1) & inv) == 0;
}

function ip2n(ip) {
	let n = 0;
	for (let o in split(ip, '.')) n = n * 256 + int(o);
	return n;
}

function ports_ok(p) {
	if (type(p) != 'string' || !match(p, RE_PORTS)) return false;
	for (let x in split(p, '-')) if (int(x) < 1 || int(x) > 65535) return false;
	return true;
}

function ssid_ok(s) {
	return type(s) == 'string' && length(s) >= 1 && length(s) <= 32 && index(s, '\n') < 0;
}

function psk_ok(k) {
	return type(k) == 'string' && length(k) >= 8 && length(k) <= 63 && match(k, /^[ -~]+$/) != null;
}

const ENCRYPTIONS = ['none', 'psk2', 'psk-mixed', 'sae', 'sae-mixed'];
const HTMODES = ['HT20', 'HT40', 'VHT20', 'VHT40', 'VHT80', 'VHT160', 'HE20', 'HE40', 'HE80', 'HE160', 'EHT20', 'EHT40', 'EHT80', 'EHT160', 'EHT320'];
const SVC_ACTIONS = ['start', 'stop', 'restart', 'reload', 'enable', 'disable'];

// ───────────────────────── sistem bilgisi ─────────────────────────

function meminfo() {
	let m = {};
	for (let l in lines(readfile('/proc/meminfo'))) {
		let r = match(l, /^([A-Za-z_()0-9]+):[ \t]+([0-9]+)/);
		if (r) m[r[1]] = int(r[2]);
	}
	let total = m.MemTotal ?? 0;
	let avail = m.MemAvailable ?? ((m.MemFree ?? 0) + (m.Buffers ?? 0) + (m.Cached ?? 0));
	return { total: total * 1024, available: avail * 1024, free: (m.MemFree ?? 0) * 1024,
	         cached: (m.Cached ?? 0) * 1024, buffers: (m.Buffers ?? 0) * 1024 };
}

function cpustat() {
	// /proc/stat ilk satır: cpu user nice system idle iowait irq softirq steal
	let l = split(readfile('/proc/stat') ?? '', '\n')[0];
	let f = split(trim(l), /[ \t]+/);
	let total = 0, idle = 0;
	for (let i = 1; i < length(f); i++) {
		total += int(f[i]);
		if (i == 4 || i == 5) idle += int(f[i]);
	}
	return { total, idle };
}

function cpucount() {
	let n = 0;
	for (let l in lines(readfile('/proc/cpuinfo')))
		if (match(l, /^processor[ \t]*:/)) n++;
	return n || 1;
}

function temps() {
	let out = [];
	for (let z in glob('/sys/class/thermal/thermal_zone*')) {
		let t = rdint(z + '/temp');
		if (t == null) continue;
		push(out, { name: rd(z + '/type') ?? z, celsius: t > 1000 ? t / 1000.0 : t });
	}
	return out;
}

function cpufreq() {
	let p = '/sys/devices/system/cpu/cpufreq/policy0';
	if (!access(p)) p = '/sys/devices/system/cpu/cpu0/cpufreq';
	if (!access(p)) return null;
	return {
		governor: rd(p + '/scaling_governor'),
		governors: split(rd(p + '/scaling_available_governors') ?? '', ' '),
		cur: rdint(p + '/scaling_cur_freq'),
		min: rdint(p + '/cpuinfo_min_freq'),
		max: rdint(p + '/cpuinfo_max_freq'),
		freqs: map(filter(split(rd(p + '/scaling_available_frequencies') ?? '', ' '), x => x != ''), x => int(x))
	};
}

function board() {
	let b = ucall('system', 'board') ?? {};
	let rel = b.release ?? {};
	if (!rel.description) {
		for (let l in lines(readfile('/etc/openwrt_release'))) {
			let r = match(l, /^DISTRIB_DESCRIPTION='?([^']*)'?/);
			if (r) rel.description = r[1];
		}
	}
	return {
		model: b.model ?? rd('/tmp/sysinfo/model') ?? 'OpenWrt',
		board: b.board_name ?? rd('/tmp/sysinfo/board_name'),
		hostname: b.hostname ?? rd('/proc/sys/kernel/hostname'),
		kernel: b.kernel ?? rd('/proc/sys/kernel/osrelease'),
		release: rel.description ?? 'OpenWrt',
		target: rel.target
	};
}

function netstat(dev) {
	if (!dev) return null;
	let p = `/sys/class/net/${dev}/statistics/`;
	if (!access(p)) return null;
	return { rx: rdint(p + 'rx_bytes') ?? 0, tx: rdint(p + 'tx_bytes') ?? 0 };
}

const UI_THEMES = ['default', 'dark', 'classic', 'tailadmin', 'tailadmin-dark', 'auto'];
const UI_LANGS = ['tr', 'en'];
const UI_LAYOUTS = ['gl', 'top', 'asus'];
const UI_RANGES = [60, 300, 900, 3600];
function ui_get() {
	let c = uci_();
	let t = c.get('hx21', 'ui', 'theme'), l = c.get('hx21', 'ui', 'lang'), y = c.get('hx21', 'ui', 'layout'), r = int(c.get('hx21', 'ui', 'range') ?? 300);
	return { theme: index(UI_THEMES, t) >= 0 ? t : 'tailadmin', lang: index(UI_LANGS, l) >= 0 ? l : 'en',
	         layout: index(UI_LAYOUTS, y) >= 0 ? y : 'gl', range: index(UI_RANGES, r) >= 0 ? r : 300 };
}

function iface_status(name) {
	let s = ucall(`network.interface.${name}`, 'status');
	if (!s) return null;
	let a4 = s['ipv4-address']?.[0];
	let a6 = s['ipv6-address']?.[0] ?? s['ipv6-prefix-assignment']?.[0];
	let gw = null;
	for (let r in (s.route ?? []))
		if (r.target == '0.0.0.0' && r.mask == 0) gw = r.nexthop;
	return {
		up: s.up ?? false,
		proto: s.proto,
		device: s.l3_device ?? s.device,
		uptime: s.uptime ?? 0,
		ipv4: a4 ? `${a4.address}/${a4.mask}` : null,
		ipv6: a6 ? `${a6.address}/${a6.mask}` : null,
		gateway: gw,
		dns: s['dns-server'] ?? []
	};
}

function radios() {
	let c = uci_();
	let st = ucall('network.wireless', 'status') ?? {};
	let out = [];
	c.foreach('wireless', 'wifi-device', s => {
		let ifaces = [];
		c.foreach('wireless', 'wifi-iface', i => {
			if (i.device != s['.name']) return;
			let rt = null;
			for (let x in (st[s['.name']]?.interfaces ?? []))
				if (x.section == i['.name']) rt = x;
			push(ifaces, {
				section: i['.name'], mode: i.mode ?? 'ap', ssid: i.ssid ?? '',
				encryption: i.encryption ?? 'none', key: i.key ?? '',
				hidden: bool(i.hidden), disabled: bool(i.disabled), isolate: bool(i.isolate),
				network: i.network ?? '', ifname: rt?.ifname ?? null,
				guest: substr(i['.name'], 0, 10) == 'hx21_guest'
			});
		});
		let band = s.band;
		if (!band) {
			let hw = s.hwmode ?? '';
			band = (hw == '11a') ? '5g' : '2g';
		}
		let rs = st[s['.name']];
		push(out, {
			name: s['.name'], band, channel: s.channel ?? 'auto', htmode: s.htmode ?? '',
			txpower: s.txpower ?? '', country: s.country ?? '', disabled: bool(s.disabled),
			cell_density: s.cell_density ?? '', up: rs?.up ?? false, ifaces
		});
	});
	return out;
}

function leases() {
	let out = [];
	for (let l in lines(readfile('/tmp/dhcp.leases'))) {
		let f = split(l, ' ');
		if (length(f) < 4) continue;
		push(out, { expires: int(f[0]), mac: lc(f[1]), ip: f[2], name: (f[3] == '*') ? null : f[3] });
	}
	return out;
}

function arp() {
	let out = [];
	let rows = lines(readfile('/proc/net/arp'));
	for (let i = 1; i < length(rows); i++) {
		let f = split(trim(rows[i]), /[ \t]+/);
		if (length(f) < 6 || f[2] == '0x0' || f[3] == '00:00:00:00:00:00') continue;
		push(out, { ip: f[0], mac: lc(f[3]), dev: f[5] });
	}
	return out;
}

function wifi_stations() {
	// hostapd.<ifname> get_clients — bağlı kablosuz istemciler
	let st = {};
	let wl = ucall('network.wireless', 'status') ?? {};
	let bandOf = {};
	for (let r in wl)
		for (let i in (wl[r].interfaces ?? []))
			if (i.ifname) bandOf[i.ifname] = { radio: r, band: wl[r].config?.band, guest: substr(i.section ?? '', 0, 10) == 'hx21_guest' };
	for (let obj in filter(ub().list() ?? [], o => substr(o, 0, 8) == 'hostapd.')) {
		let ifname = substr(obj, 8);
		let r = ucall(obj, 'get_clients');
		for (let mac in (r?.clients ?? {})) {
			let x = r.clients[mac];
			st[lc(mac)] = {
				ifname, band: bandOf[ifname]?.band, guest: bandOf[ifname]?.guest ?? false,
				signal: x.signal, rx: x.bytes?.rx, tx: x.bytes?.tx,
				rate: x.rate?.rx ? int(x.rate.rx / 1000) : null,
				connected: x.connected_time ?? null
			};
		}
	}
	return st;
}

function blocked_macs() {
	let c = uci_();
	let out = {};
	c.foreach('firewall', 'rule', s => {
		if (substr(s['.name'], 0, 10) == 'hx21_block') {
			let m = s.src_mac;
			if (type(m) == 'array') m = m[0];
			if (m) out[lc(m)] = s['.name'];
		}
	});
	return out;
}

function static_hosts() {
	let c = uci_();
	let out = [];
	c.foreach('dhcp', 'host', s => {
		let mac = s.mac;
		if (type(mac) == 'array') mac = mac[0];
		push(out, { section: s['.name'], name: s.name ?? '', mac: lc(mac ?? ''), ip: s.ip ?? '' });
	});
	return out;
}

// ───────────────────────── güvenli uygula (geri alma) ─────────────────────────

const RELOAD = {
	network:        '/etc/init.d/network reload',
	wireless:       'wifi reload',
	firewall:       '/etc/init.d/firewall reload',
	dhcp:           '/etc/init.d/dnsmasq reload; [ -x /etc/init.d/odhcpd ] && /etc/init.d/odhcpd reload',
	system:         '/etc/init.d/system reload; /etc/init.d/sysntpd restart; /etc/init.d/led restart',
	sqm:            '/etc/init.d/sqm restart',
	'adblock-fast': '/etc/init.d/adblock-fast restart',
	ddns:           '/etc/init.d/ddns restart',
	upnpd:          '/etc/init.d/miniupnpd restart',
	openvpn:        '/etc/init.d/openvpn restart',
	dropbear:       '/etc/init.d/dropbear restart',
	uhttpd:         '/etc/init.d/uhttpd restart',
	fstab:          'block mount'
};
// Bağlantıyı koparabilecek yapılandırmalar: onaylanmazsa geri alınır
const ROLLBACK_CFGS = [ 'network', 'firewall', 'wireless', 'dhcp' ];

function reload_cmd(configs) {
	return join('; ', map(configs, x => RELOAD[x] ?? ''));
}

function rb_state() {
	let a = rd(RB_DIR + '/armed');
	if (!a) return { pending: false };
	let f = split(a, ' ');
	let left = int(f[0]) - time();
	return { pending: left > 0, seconds: left > 0 ? left : 0 };
}

// Commit ÖNCESİ çağrılır. Bekleyen bir değişiklik varsa ilk anlık görüntü
// korunur (90 sn içinde art arda yapılan değişikliklerin hepsi birlikte geri alınır).
function rb_snapshot(configs) {
	let pending = rb_state().pending;
	mkdir(RB_DIR);
	if (!pending)
		for (let f in glob(RB_DIR + '/*')) unlink(f);
	for (let cfg in configs) {
		if (pending && access(`${RB_DIR}/${cfg}`)) continue;
		let d = readfile('/etc/config/' + cfg);
		if (d != null) writefile(`${RB_DIR}/${cfg}`, d);
	}
}

// Commit SONRASI: değişikliği uygula, süreyi (yeniden) başlat, gerekirse bekçiyi kur.
function rb_arm(configs) {
	writefile(RB_DIR + '/armed', sprintf('%d %d', time() + RB_SECS, RB_SECS));
	if (access(RB_DIR + '/watcher')) {
		bg(reload_cmd(configs));          // bekçi zaten çalışıyor; süre uzatıldı
		return { pending: true, seconds: RB_SECS };
	}
	writefile(RB_DIR + '/watcher', '1');
	let cases = join(' ', map(keys(RELOAD), k => `${k}) ${RELOAD[k]} ;;`));
	system(`( sleep 1; ${reload_cmd(configs)}; ` +
	       `while [ -f ${RB_DIR}/armed ] && [ $(date +%s) -lt $(cut -d' ' -f1 ${RB_DIR}/armed) ]; do sleep 2; done; ` +
	       `if [ -f ${RB_DIR}/armed ]; then rm -f ${RB_DIR}/armed; ` +
	       `for f in ${RB_DIR}/*; do n=\${f##*/}; [ "$n" = watcher ] && continue; cp "$f" /etc/config/$n; ` +
	       `case "$n" in ${cases} esac; done; logger -t hx21 'onaylanmadi, eski ayarlar geri yuklendi'; fi; ` +
	       `rm -f ${RB_DIR}/watcher ) >/dev/null 2>&1 &`);
	return { pending: true, seconds: RB_SECS };
}


// ───────────────────────── misafir ağı ─────────────────────────

function guest_subnet(c) {
	let lan = c.get('network', 'lan', 'ipaddr') ?? '192.168.1.1';
	if (type(lan) == 'array') lan = lan[0];
	lan = split(lan, '/')[0];
	for (let n = 33; n < 250; n++) {
		let cand = `192.168.${n}.1`;
		if (split(lan, '.')[2] != ('' + n)) return cand;
	}
	return '192.168.33.1';
}

function guest_ensure(c) {
	if (!c.get('network', 'hx21_guest_br')) {
		c.set('network', 'hx21_guest_br', 'device');
		c.set('network', 'hx21_guest_br', 'name', 'br-guest');
		c.set('network', 'hx21_guest_br', 'type', 'bridge');
		c.set('network', 'hx21_guest_br', 'bridge_empty', '1');
	}
	if (!c.get('network', 'guest')) {
		c.set('network', 'guest', 'interface');
		c.set('network', 'guest', 'proto', 'static');
		c.set('network', 'guest', 'device', 'br-guest');
		c.set('network', 'guest', 'ipaddr', guest_subnet(c));
		c.set('network', 'guest', 'netmask', '255.255.255.0');
	}
	if (!c.get('dhcp', 'guest')) {
		c.set('dhcp', 'guest', 'dhcp');
		c.set('dhcp', 'guest', 'interface', 'guest');
		c.set('dhcp', 'guest', 'start', '100');
		c.set('dhcp', 'guest', 'limit', '150');
		c.set('dhcp', 'guest', 'leasetime', '2h');
	}
	if (!c.get('firewall', 'hx21_guest_zone')) {
		c.set('firewall', 'hx21_guest_zone', 'zone');
		c.set('firewall', 'hx21_guest_zone', 'name', 'guest');
		c.set('firewall', 'hx21_guest_zone', 'network', ['guest']);
		c.set('firewall', 'hx21_guest_zone', 'input', 'REJECT');
		c.set('firewall', 'hx21_guest_zone', 'output', 'ACCEPT');
		c.set('firewall', 'hx21_guest_zone', 'forward', 'REJECT');

		c.set('firewall', 'hx21_guest_fwd', 'forwarding');
		c.set('firewall', 'hx21_guest_fwd', 'src', 'guest');
		c.set('firewall', 'hx21_guest_fwd', 'dest', 'wan');

		c.set('firewall', 'hx21_guest_dns', 'rule');
		c.set('firewall', 'hx21_guest_dns', 'name', 'hx21-Guest-DNS');
		c.set('firewall', 'hx21_guest_dns', 'src', 'guest');
		c.set('firewall', 'hx21_guest_dns', 'dest_port', '53');
		c.set('firewall', 'hx21_guest_dns', 'proto', ['tcp', 'udp']);
		c.set('firewall', 'hx21_guest_dns', 'target', 'ACCEPT');

		c.set('firewall', 'hx21_guest_dhcp', 'rule');
		c.set('firewall', 'hx21_guest_dhcp', 'name', 'hx21-Guest-DHCP');
		c.set('firewall', 'hx21_guest_dhcp', 'src', 'guest');
		c.set('firewall', 'hx21_guest_dhcp', 'dest_port', '67-68');
		c.set('firewall', 'hx21_guest_dhcp', 'proto', ['udp']);
		c.set('firewall', 'hx21_guest_dhcp', 'target', 'ACCEPT');
	}
}

// ───────────────────────── kullanıcı zamanlayıcısı (cron) ─────────────────────────

const CRON = '/etc/crontabs/root';
const CRON_TAG = '# hx21-wifi';

function cron_lines() {
	return split(readfile(CRON) ?? '', '\n');
}

function schedule_get() {
	let r = { enabled: false, off: '00:00', on: '07:00', days: '*' };
	for (let l in cron_lines()) {
		if (index(l, CRON_TAG) < 0) continue;
		let m = match(l, /^([0-9]+) ([0-9]+) \* \* ([0-9,*-]+) .*wifi (down|up)/);
		if (!m) continue;
		r.enabled = true;
		r.days = m[3];
		let hm = sprintf('%02d:%02d', int(m[2]), int(m[1]));
		if (m[4] == 'down') r.off = hm; else r.on = hm;
	}
	return r;
}

function schedule_set(enabled, off, on, days) {
	let keep = filter(cron_lines(), l => index(l, CRON_TAG) < 0 && l != '');
	if (enabled) {
		let a = split(off, ':'), b = split(on, ':');
		push(keep, sprintf('%d %d * * %s /sbin/wifi down %s', int(a[1]), int(a[0]), days, CRON_TAG));
		push(keep, sprintf('%d %d * * %s /sbin/wifi up %s', int(b[1]), int(b[0]), days, CRON_TAG));
	}
	mkdir('/etc/crontabs');
	writefile(CRON, join('\n', keep) + '\n');
	bg('/etc/init.d/cron enable; /etc/init.d/cron restart');
}

// ───────────────────────── LED ─────────────────────────

function leds() {
	let out = [];
	for (let n in (lsdir('/sys/class/leds') ?? [])) {
		let p = `/sys/class/leds/${n}`;
		let trig = rd(p + '/trigger') ?? '';
		let cur = match(trig, /\[([^\]]+)\]/);
		push(out, { name: n, brightness: rdint(p + '/brightness') ?? 0,
		            max: rdint(p + '/max_brightness') ?? 1, trigger: cur ? cur[1] : 'none' });
	}
	return sort(out, (a, b) => (a.name < b.name) ? -1 : 1);
}

// ═════════ Şema tabanlı UCI yönetimi ═════════
// Tarayıcı yalnız burada izin verilen config/bölüm/seçeneklere yazabilir;
// her değer tipine göre sunucuda doğrulanır.

const RE_DEV  = /^[A-Za-z0-9._@:-]{1,15}$/;
const RE_UCI  = /^[A-Za-z0-9_]{1,32}$/;
const RE_IP6  = /^[0-9A-Fa-f:.]{2,45}$/;
// not: OpenWrt'nin musl kütüphanesinde {m,n} üst sınırı 255'tir (RE_DUP_MAX); uzunluk ayrıca denetlenir
const RE_URL  = /^https?:\/\/[^ \t\n'"`]+$/;
const RE_PATH = /^\/[A-Za-z0-9._\/-]{0,200}$/;

function is_ip6(s) { return type(s) == 'string' && match(s, RE_IP6) != null && index(s, ':') >= 0; }
function prefix_ok(s, max) { return match(s, /^[0-9]{1,3}$/) != null && int(s) <= max; }

const V = {
	bool:  (v) => (v === true || v === false || v === '0' || v === '1' || v === 0 || v === 1),
	str:   (v, a) => type(v) == 'string' && length(v) <= (a ?? 255) && index(v, '\n') < 0,
	int:   (v, a, b) => match('' + v, /^-?[0-9]{1,10}$/) != null && (a == null || int(v) >= a) && (b == null || int(v) <= b),
	enum:  (v, list) => index(list, '' + v) >= 0,
	ip4:   (v) => is_ip4(v),
	ip4cidr: (v) => { let p = split('' + v, '/'); return is_ip4(p[0]) && (length(p) == 1 || (length(p) == 2 && prefix_ok(p[1], 32))); },
	ip6:   (v) => is_ip6(v),
	ip6cidr: (v) => { let p = split('' + v, '/'); return is_ip6(p[0]) && (length(p) == 1 || (length(p) == 2 && prefix_ok(p[1], 128))); },
	mask:  (v) => mask_ok(v),
	mac:   (v) => is_mac(v),
	host:  (v) => is_host(v),
	hostname: (v) => type(v) == 'string' && match(v, RE_HOSTNAME) != null,
	dev:   (v) => type(v) == 'string' && match(v, RE_DEV) != null,
	uci:   (v) => type(v) == 'string' && match(v, RE_UCI) != null,
	port:  (v) => { for (let p in split('' + v, ' ')) if (!ports_ok(p) && !match(p, /^[0-9]{1,5}:[0-9]{1,5}$/)) return false; return true; },
	url:   (v) => type(v) == 'string' && length(v) <= 512 && match(v, RE_URL) != null,
	path:  (v) => type(v) == 'string' && match(v, RE_PATH) != null && index(v, '..') < 0,
	dnsaddr: (v) => type(v) == 'string' && match(v, /^\/[A-Za-z0-9.*\/_-]{1,200}\/([0-9A-Fa-f:.#]{0,45})?$/) != null,
	dnsserver: (v) => type(v) == 'string' && (match(v, /^(\/[A-Za-z0-9._-]*\/)?[0-9A-Fa-f:.#]{2,60}$/) != null),
	dhcpopt: (v) => type(v) == 'string' && match(v, /^[A-Za-z0-9:_-]{1,32},[ -~]{0,200}$/) != null,
	icmp:  (v) => type(v) == 'string' && match(v, /^[a-z0-9-]{1,40}$/) != null,
	leasetime: (v) => match('' + v, /^([0-9]+[smhdw]?|infinite)$/) != null,
	tz:    (v) => type(v) == 'string' && match(v, RE_TZ) != null,
	channel: (v) => ('' + v) == 'auto' || (match('' + v, /^[0-9]{1,3}$/) != null && int(v) >= 1 && int(v) <= 233),
	country: (v) => type(v) == 'string' && match(v, /^([A-Z]{2}|00)$/) != null
};
V.ipany = (v) => V.ip4cidr(v) || V.ip6cidr(v);
V.wgkey = (v) => type(v) == 'string' && match(v, /^[A-Za-z0-9+\/]{42}[AEIMQUYcgkosw048]=$/) != null;
V.ports = (v) => type(v) == 'string' && match(v, /^[0-9]{1,5}(-[0-9]{1,5})?$/) != null;
V.ipr = (v) => type(v) == 'string' && match(v, /^[0-9.]{7,15}(\/[0-9]{1,2})?$/) != null;

// [tip, arg1, arg2] ; liste için ['list', tip, arg]
// açık erişim noktalarının SSID'leri (ASUS düzeni durum satırı)
function ap_ssids() {
	let c = uci_(), r = [];
	c.foreach('wireless', 'wifi-iface', s => {
		if ((s.mode ?? 'ap') == 'ap' && s.disabled != '1' && s.ssid && index(r, s.ssid) < 0) push(r, s.ssid);
	});
	return r;
}
// ── WAN yardımcıları ──
const WAN_OPTS = [ 'ipaddr', 'netmask', 'gateway', 'username', 'password', 'dns', 'peerdns', 'mtu', 'auto', 'defaultroute',
	'metric', 'hostname', 'broadcast', 'clientid', 'vendorid', 'ac', 'ac_mac', 'service', 'host_uniq', 'ppp_ipv6',
	'reqprefix', 'norelease', 'keepalive', 'demand', 'vpi', 'vci', 'atmdev', 'encaps' ];
// PPPoA: netifd ppp.sh bu türü yalnız ppp-mod-pppoa (pppd pppoatm eklentisi) kuruluysa tanır
const pppoa_ok = () => length(glob('/usr/lib/pppd/*/pppoatm.so') ?? []) > 0;
// LuCI (interfaces.js) annex listesiyle aynı
const DSL_ANNEX = [ '', 'a', 'b', 'j', 'm', 'at1', 'admt', 'bdmt', 'alite', 'a2', 'b2', 'l', 'm2', 'a2p', 'b2p', 'm2p' ];
function num_ok(v, lo, hi) {
	if (v == null || v == '') return true;
	v = '' + v;
	return match(v, /^[0-9]{1,6}$/) != null && int(v) >= lo && int(v) <= hi;
}
function str_ok(v, n) { return v == null || (type(v) == 'string' && length(v) <= n && !match(v, /[\n\r\t'"`\\]/)); }
function hex_ok(v) { return v == null || v == '' || (type(v) == 'string' && length(v) <= 128 && match(v, /^([0-9A-Fa-f]{2})+$/) != null); }
// LuCI ile aynı: board.json'daki dsl.modem varsa DSL ayarları gösterilir
function dsl_modem() {
	let b = null;
	try { b = json(rd('/etc/board.json') ?? '{}'); } catch (e) { b = null; }
	return b?.dsl?.modem ?? null;
}
function dev_sid(c, name) {
	let r = null;
	if (!name) return null;
	c.foreach('network', 'device', s => { if (s.name == name && r == null) r = s['.name']; });
	return r;
}
// cihaz wan/wan6 dışında bir arabirimde kullanılıyor mu
function dev_used(c, name) {
	let u = false;
	c.foreach('network', 'interface', s => { if (s['.name'] != 'wan' && s['.name'] != 'wan6' && s.device == name) u = true; });
	return u;
}
// WAN cihazı: taban port, VLAN (8021q bölümü ya da "eth1.35" gibi örtük), MAC
function wan_dev(c) {
	let dev = c.get('network', 'wan', 'device') ?? '';
	let base = dev, vlan = null;
	let sid = dev_sid(c, dev), s = sid ? c.get_all('network', sid) : null;
	if (s && s.type == '8021q' && s.ifname) {
		let q = s.egress_qos_mapping ?? [];
		vlan = { vid: int(s.vid ?? 0), qos: (type(q) == 'string') ? split(q, ' ') : q, sid };
		base = s.ifname;
	} else {
		let m = match(dev, /^(.+)\.([0-9]{1,4})$/);
		if (m && !s) { base = m[1]; vlan = { vid: int(m[2]), qos: [], sid: null }; }
	}
	let ms = dev_sid(c, dev);
	return { dev, base, vlan, macaddr: ms ? (c.get('network', ms, 'macaddr') ?? '') : '',
		hwmac: rd('/sys/class/net/' + dev + '/address') ?? rd('/sys/class/net/' + base + '/address') ?? '' };
}

const PROTO = [ 'static', 'dhcp', 'dhcpv6', 'pppoe', 'none', 'wireguard' ];
const FWPOL = [ 'ACCEPT', 'REJECT', 'DROP' ];
const ENC_ALL = [ 'none', 'psk', 'psk2', 'psk-mixed', 'sae', 'sae-mixed', 'owe' ];

const SCHEMA = {
	network: {
		interface: { named: true, opts: {
			proto: ['enum', PROTO], device: ['dev'], ipaddr: ['ip4cidr'], netmask: ['mask'], gateway: ['ip4'],
			broadcast: ['ip4'], dns: ['list', 'ipany'], peerdns: ['bool'], metric: ['int', 0, 9999],
			mtu: ['int', 576, 9200], auto: ['bool'], defaultroute: ['bool'], hostname: ['str', 63], clientid: ['str', 64],
			username: ['str', 128], password: ['str', 128], service: ['str', 64], ac: ['str', 64], keepalive: ['str', 16],
			ip6assign: ['int', 0, 64], ip6hint: ['str', 8], ip6addr: ['list', 'ip6cidr'], ip6gw: ['ip6'],
			ip6prefix: ['list', 'ip6cidr'], ip6class: ['list', 'str', 32], delegate: ['bool'], ipv6: ['enum', ['0', '1', 'auto']],
			reqaddress: ['enum', ['try', 'force', 'none']], reqprefix: ['str', 8], force_link: ['bool'],
			private_key: ['wgkey'], listen_port: ['int', 1, 65535], addresses: ['list', 'ipany'], nohostroute: ['bool'], fwmark: ['str', 16]
		} },
		device: { opts: {
			name: ['dev'], type: ['enum', ['bridge', '8021q', '8021ad']], ports: ['list', 'dev'], ifname: ['dev'],
			vid: ['int', 1, 4094], macaddr: ['mac'], mtu: ['int', 576, 9200], bridge_empty: ['bool'], stp: ['bool'],
			igmp_snooping: ['bool'], ipv6: ['bool'], disabled: ['bool']
		} },
		'bridge-vlan': { opts: { device: ['dev'], vlan: ['int', 1, 4094], ports: ['list', 'str', 24] } },
		route: { opts: { interface: ['uci'], target: ['ip4cidr'], netmask: ['mask'], gateway: ['ip4'], metric: ['int', 0, 9999],
		                 mtu: ['int', 576, 9200], table: ['str', 16], type: ['enum', ['unicast', 'local', 'broadcast', 'multicast', 'unreachable', 'prohibit', 'blackhole', 'anycast']], onlink: ['bool'], disabled: ['bool'] } },
		route6: { opts: { interface: ['uci'], target: ['ip6cidr'], gateway: ['ip6'], metric: ['int', 0, 9999], mtu: ['int', 576, 9200], table: ['str', 16], disabled: ['bool'] } }
	},
	firewall: {
		defaults: { opts: { input: ['enum', FWPOL], output: ['enum', FWPOL], forward: ['enum', FWPOL], syn_flood: ['bool'], synflood_protect: ['bool'],
		                    drop_invalid: ['bool'], flow_offloading: ['bool'], flow_offloading_hw: ['bool'] } },
		zone: { opts: { name: ['uci'], network: ['list', 'uci'], input: ['enum', FWPOL], output: ['enum', FWPOL], forward: ['enum', FWPOL],
		                masq: ['bool'], masq6: ['bool'], mtu_fix: ['bool'], family: ['enum', ['any', 'ipv4', 'ipv6']], log: ['bool'] } },
		forwarding: { opts: { src: ['uci'], dest: ['uci'], family: ['enum', ['any', 'ipv4', 'ipv6']], enabled: ['bool'] } },
		rule: { opts: { name: ['str', 64], src: ['str', 32], dest: ['str', 32], proto: ['list', 'enum', ['all', 'tcp', 'udp', 'icmp', 'icmpv6', 'igmp', 'esp', 'gre']],
		                src_ip: ['list', 'ipany'], dest_ip: ['list', 'ipany'], src_mac: ['list', 'mac'], src_port: ['port'], dest_port: ['port'],
		                icmp_type: ['list', 'icmp'], family: ['enum', ['any', 'ipv4', 'ipv6']], target: ['enum', ['ACCEPT', 'REJECT', 'DROP', 'NOTRACK']],
		                enabled: ['bool'], limit: ['str', 16] } },
		redirect: { opts: { name: ['str', 64], src: ['uci'], dest: ['uci'], proto: ['list', 'enum', ['tcp', 'udp', 'icmp', 'all']], src_dport: ['port'],
		                    dest_ip: ['ip4'], dest_port: ['port'], src_ip: ['list', 'ipany'], target: ['enum', ['DNAT', 'SNAT']], reflection: ['bool'], enabled: ['bool'] } },
		nat: { opts: { name: ['str', 64], src: ['uci'], src_ip: ['list', 'ipany'], dest_ip: ['list', 'ipany'], dest_port: ['port'],
		               proto: ['list', 'enum', ['all', 'tcp', 'udp']], target: ['enum', ['SNAT', 'MASQUERADE', 'ACCEPT']], snat_ip: ['ip4'], snat_port: ['port'],
		               family: ['enum', ['any', 'ipv4', 'ipv6']], enabled: ['bool'] } }
	},
	dhcp: {
		dnsmasq: { opts: { domain: ['hostname'], local: ['str', 64], domainneeded: ['bool'], boguspriv: ['bool'], rebind_protection: ['bool'],
		                   rebind_localhost: ['bool'], localservice: ['bool'], authoritative: ['bool'], sequential_ip: ['bool'], filterwin2k: ['bool'],
		                   noresolv: ['bool'], server: ['list', 'dnsserver'], address: ['list', 'dnsaddr'], cachesize: ['int', 0, 10000],
		                   logqueries: ['bool'], filter_aaaa: ['bool'], filter_a: ['bool'], strictorder: ['bool'], allservers: ['bool'],
		                   rebind_domain: ['list', 'host'], dnsforwardmax: ['int', 1, 1000] } },
		dhcp: { opts: { interface: ['uci'], start: ['int', 1, 65000], limit: ['int', 1, 65000], leasetime: ['leasetime'], ignore: ['bool'],
		                dhcpv4: ['enum', ['server', 'disabled']], dhcpv6: ['enum', ['server', 'relay', 'hybrid', 'disabled']],
		                ra: ['enum', ['server', 'relay', 'hybrid', 'disabled']], ra_flags: ['list', 'enum', ['managed-config', 'other-config', 'home-agent', 'none']],
		                ra_slaac: ['bool'], ndp: ['enum', ['relay', 'hybrid', 'disabled']], master: ['bool'], force: ['bool'],
		                dhcp_option: ['list', 'dhcpopt'], dns: ['list', 'ipany'], dns_service: ['bool'] } },
		host: { opts: { name: ['hostname'], mac: ['list', 'mac'], ip: ['ip4'], hostid: ['str', 32], leasetime: ['leasetime'], dns: ['bool'] } },
		domain: { opts: { name: ['host'], ip: ['ipany'] } },
		cname: { opts: { cname: ['host'], target: ['host'] } }
	},
	wireless: {
		'wifi-device': { opts: { channel: ['channel'], htmode: ['enum', HTMODES], txpower: ['int', 1, 30], country: ['country'], disabled: ['bool'],
		                         cell_density: ['int', 0, 3], distance: ['int', 0, 100000], noscan: ['bool'], legacy_rates: ['bool'],
		                         beacon_int: ['int', 15, 65535], log_level: ['int', 0, 4] } },
		'wifi-iface': { opts: { device: ['uci'], mode: ['enum', ['ap', 'sta', 'mesh', 'adhoc']], ssid: ['str', 32], bssid: ['mac'],
		                        encryption: ['enum', ENC_ALL], key: ['str', 64], network: ['list', 'uci'], hidden: ['bool'], isolate: ['bool'],
		                        disabled: ['bool'], macfilter: ['enum', ['disable', 'allow', 'deny']], maclist: ['list', 'mac'],
		                        ieee80211r: ['bool'], ieee80211w: ['enum', ['0', '1', '2']], wds: ['bool'], mesh_id: ['str', 32],
		                        max_inactivity: ['int', 1, 86400], disassoc_low_ack: ['bool'], wmm: ['bool'], short_preamble: ['bool'],
		                        dtim_period: ['int', 1, 255], maxassoc: ['int', 1, 512], ifname: ['dev'] } }
	},
	sqm: {
		queue: { opts: { enabled: ['bool'], interface: ['dev'], download: ['int', 0, 100000000], upload: ['int', 0, 100000000],
		                 qdisc: ['enum', ['cake', 'fq_codel']], script: ['enum', ['piece_of_cake.qos', 'layer_cake.qos', 'simple.qos', 'simplest.qos', 'simplest_tbf.qos']],
		                 linklayer: ['enum', ['none', 'ethernet', 'atm']], overhead: ['int', -64, 256], qdisc_advanced: ['bool'],
		                 ingress_ecn: ['enum', ['ECN', 'NOECN']], egress_ecn: ['enum', ['ECN', 'NOECN']], debug_logging: ['bool'], verbosity: ['int', 0, 10] } }
	},
	'adblock-fast': {
		'adblock-fast': { opts: { enabled: ['bool'], dns: ['enum', ['dnsmasq.addnhosts', 'dnsmasq.conf', 'dnsmasq.ipset', 'dnsmasq.nftset', 'dnsmasq.servers', 'smartdns.domainset', 'unbound.adb_list']],
		                          force_dns: ['bool'], allowed_domain: ['list', 'host'], blocked_domain: ['list', 'host'], parallel_downloads: ['int', 1, 16],
		                          verbosity: ['int', 0, 2], compressed_cache: ['bool'], config_update_enabled: ['bool'] } },
		file_url: { opts: { name: ['str', 80], url: ['url'], action: ['enum', ['block', 'allow']], enabled: ['bool'], size: ['int', 0, 2000000000] } }
	},
	dropbear: {
		dropbear: { opts: { enable: ['bool'], Port: ['int', 1, 65535], Interface: ['str', 32], PasswordAuth: ['enum', ['on', 'off']],
		                    RootPasswordAuth: ['enum', ['on', 'off']], RootLogin: ['enum', ['on', 'off']], GatewayPorts: ['enum', ['on', 'off']] } }
	},
	uhttpd: {
		uhttpd: { opts: { redirect_https: ['bool'], rfc1918_filter: ['bool'] } }
	},
	system: {
		led: { opts: { name: ['str', 64], sysfs: ['str', 64], trigger: ['str', 40], default: ['bool'], dev: ['dev'], mode: ['list', 'enum', ['link', 'tx', 'rx']],
		               delayon: ['int', 0, 100000], delayoff: ['int', 0, 100000], interval: ['int', 0, 100000] } }
	},
	ddns: {
		ddns: { opts: { upd_privateip: ['bool'], ddns_dateformat: ['str', 32], ddns_loglines: ['int', 1, 10000], use_curl: ['bool'] } },
		service: { named: true, opts: {
			enabled: ['bool'], service_name: ['str', 64], update_url: ['url'], lookup_host: ['host'], domain: ['str', 255],
			username: ['str', 128], password: ['str', 255], param_enc: ['str', 128], param_opt: ['str', 128], use_ipv6: ['bool'],
			ip_source: ['enum', ['network', 'web', 'interface', 'script']], ip_network: ['uci'], ip_interface: ['dev'], ip_url: ['url'],
			interface: ['uci'], use_https: ['bool'], cacert: ['str', 128], force_ipversion: ['bool'], dns_server: ['host'], force_dnstcp: ['bool'],
			check_interval: ['int', 1, 100000], check_unit: ['enum', ['seconds', 'minutes', 'hours', 'days']],
			force_interval: ['int', 0, 100000], force_unit: ['enum', ['minutes', 'hours', 'days']],
			retry_max_count: ['int', 0, 100], retry_interval: ['int', 1, 100000], retry_unit: ['enum', ['seconds', 'minutes', 'hours']],
			use_syslog: ['int', 0, 4], use_logfile: ['bool']
		} }
	},
	upnpd: {
		upnpd: { opts: { enabled: ['bool'], enable_natpmp: ['bool'], enable_upnp: ['bool'], secure_mode: ['bool'], log_output: ['bool'],
		                 download: ['int', 0, 100000000], upload: ['int', 0, 100000000], internal_iface: ['uci'], external_iface: ['uci'],
		                 port: ['int', 0, 65535], notify_interval: ['int', 0, 86400], presentation_url: ['url'], upnp_lease_file: ['path'],
		                 igdv1: ['bool'], use_stun: ['bool'], stun_host: ['host'], stun_port: ['int', 1, 65535] } },
		perm_rule: { opts: { action: ['enum', ['allow', 'deny']], ext_ports: ['ports'], int_addr: ['ipr'], int_ports: ['ports'], comment: ['str', 64] } }
	},
	openvpn: {
		openvpn: { named: true, opts: { enabled: ['bool'], config: ['path'] } }
	},
	fstab: {
		global: { opts: { anon_mount: ['bool'], anon_swap: ['bool'], auto_mount: ['bool'], auto_swap: ['bool'], check_fs: ['bool'], delay_root: ['int', 0, 60] } },
		mount: { opts: { target: ['path'], uuid: ['str', 64], label: ['str', 64], device: ['path'], enabled: ['bool'], fstype: ['str', 16], options: ['str', 128], enabled_fsck: ['bool'] } },
		swap: { opts: { uuid: ['str', 64], device: ['path'], enabled: ['bool'] } }
	}
};

// WireGuard eşleri "wireguard_<arayüz>" türündedir (tür adı arayüze göre değişir)
const WG_PEER = { opts: {
	description: ['str', 64], public_key: ['wgkey'], private_key: ['wgkey'], preshared_key: ['wgkey'], allowed_ips: ['list', 'ipany'],
	route_allowed_ips: ['bool'], endpoint_host: ['host'], endpoint_port: ['int', 1, 65535], persistent_keepalive: ['int', 0, 65535], disabled: ['bool']
} };
function sdef(cfg, t) {
	let d = SCHEMA[cfg]?.[t];
	if (d) return d;
	if (cfg == 'network' && type(t) == 'string' && match(t, /^wireguard_[A-Za-z0-9_]{1,32}$/)) return WG_PEER;
	return null;
}

function v_check(spec, val) {
	let t = spec[0];
	if (t == 'list') {
		let items = (type(val) == 'array') ? val : (val == null || val == '' ? [] : [val]);
		for (let x in items) if (!v_check(slice(spec, 1), x)) return false;
		return true;
	}
	let f = V[t];
	return f ? f(val, spec[1], spec[2]) : false;
}

function v_norm(spec, val) {
	if (spec[0] == 'list') return map((type(val) == 'array') ? val : (val == null || val == '' ? [] : [val]), x => '' + x);
	if (spec[0] == 'bool') return (val === true || val === 1 || val === '1') ? '1' : '0';
	return '' + val;
}

const OPT_LABEL_ERR = 'Geçersiz değer';

function cfg_exists(config) {
	return access('/etc/config/' + config) ? true : false;
}

function sections_of(config) {
	let c = uci_();
	let out = [];
	if (!cfg_exists(config)) return out;
	c.load(config);
	c.foreach(config, null, s => {
		let o = {};
		for (let k in s) o[k] = s[k];
		push(out, o);
	});
	return out;
}

// Kaydet + uygula. Döner: { ok, section, pending? }
function cfg_apply(configs) {
	let rb = filter(configs, x => index(ROLLBACK_CFGS, x) >= 0);
	let rest = filter(configs, x => index(ROLLBACK_CFGS, x) < 0);
	if (length(rest)) bg(reload_cmd(rest));
	if (length(rb)) return rb_arm(rb);
	return {};
}

// ═════════ Dosya düzenleyici, paketler, işler ═════════

const EDIT_FILES = {
	crontab: { path: '/etc/crontabs/root', after: '/etc/init.d/cron enable; /etc/init.d/cron restart',
	           check: function(t) {
	               let n = 0;
	               for (let l in split(t, '\n')) {
	                   n++;
	                   l = trim(l);
	                   if (l == '' || substr(l, 0, 1) == '#') continue;
	                   if (match(l, /^[A-Z_]+=/)) continue;
	                   if (length(split(l, /[ \t]+/)) < 6) return `${n}. satır geçersiz: dakika saat gün ay haftanın-günü komut`;
	               }
	               return null;
	           } },
	rclocal: { path: '/etc/rc.local' },
	authkeys: { path: '/etc/dropbear/authorized_keys', mode: '600',
	            check: function(t) {
	                let n = 0;
	                for (let l in split(t, '\n')) {
	                    n++;
	                    l = trim(l);
	                    if (l == '' || substr(l, 0, 1) == '#') continue;
	                    if (!match(l, /^(ssh-(rsa|ed25519|dss)|ecdsa-sha2-[a-z0-9-]+|sk-[a-z0-9@.-]+) [A-Za-z0-9+\/=]{20,}( .*)?$/)) return `${n}. satır geçerli bir SSH açık anahtarı değil`;
	                }
	                return null;
	            } }
};

const PKG = access('/usr/bin/apk') || access('/sbin/apk') ? 'apk' : 'opkg';
const JOB_DIR = '/tmp/hx21-jobs';
const FW_FILE = '/tmp/hx21-firmware.bin';
const PROTECTED_PKGS = [ 'rpcd', 'rpcd-mod-ucode', 'ucode', 'libucode', 'ucode-mod-fs', 'ucode-mod-uci', 'ucode-mod-ubus', 'ucode-mod-uloop',
	'uhttpd', 'uhttpd-mod-ubus', 'cgi-io', 'busybox', 'base-files', 'procd', 'ubus', 'ubusd', 'netifd', 'uci', 'libuci', 'libubox',
	'libubus', 'apk-mbedtls', 'apk-openssl', 'opkg', 'kernel', 'musl', 'libc', 'libgcc', 'fstools', 'firewall4', 'dropbear' ];

// Firmware ile güncellenmesi gereken paketler (paket yöneticisiyle güncellemek router'ı açılmaz hale getirebilir)
function pkg_risky(n) {
	return match(n, /^(kmod-|kernel$|base-files$|libc$|musl$|procd|ubus|ubox|netifd$|fstools$|busybox$|apk-|opkg$)/) ? true : false;
}

// Paket listesinin yaşı (sn): panelin kaydı ya da paket yöneticisinin önbellek dosyaları; yoksa null
function pkg_lists_age() {
	let newest = 0;
	let st = stat('/tmp/hx21-pkg-lists');
	if (st) newest = st.mtime;
	for (let pat in ['/var/opkg-lists/*', '/var/cache/apk/*', '/tmp/apk-cache/*', '/etc/apk/cache/*'])
		for (let f in (glob(pat) ?? [])) { let x = stat(f); if (x && x.mtime > newest) newest = x.mtime; }
	return newest ? time() - newest : null;
}

function installed_pkgs() {
	let out = {};
	if (PKG == 'apk') {
		let name = null;
		for (let l in split(readfile('/lib/apk/db/installed') ?? '', '\n')) {
			if (substr(l, 0, 2) == 'P:') name = substr(l, 2);
			else if (substr(l, 0, 2) == 'V:' && name) { out[name] = substr(l, 2); name = null; }
		}
	} else {
		for (let l in lines(sh('opkg list-installed'))) {
			let m = match(l, /^([^ ]+) - (.*)$/);
			if (m) out[m[1]] = m[2];
		}
	}
	return out;
}

// ── Gelişmiş ayarlar / WireGuard / OpenVPN yardımcıları ──
const RE_CFGNAME = /^[A-Za-z0-9_.-]{1,40}$/;
const RE_SECID = /^[A-Za-z0-9_]{1,64}$/;
const RE_OPTNAME = /^[A-Za-z0-9_]{1,64}$/;
function uci_cfg_ok(cfg) {
	return type(cfg) == 'string' && match(cfg, RE_CFGNAME) != null && index(cfg, '..') < 0 && cfg_exists(cfg);
}
function uci_list(v) {
	return (v == null) ? [] : (type(v) == 'array') ? [ ...v ] : filter(split('' + v, /[ \t]+/), x => x != '');
}
// Bilinen yapılandırmalar kendi komutuyla (ağ ayarları geri alma korumasıyla), diğerleri procd'nin reload_config'iyle
function uci_apply(cfg) {
	if (RELOAD[cfg]) return cfg_apply([cfg]);
	bg('reload_config');
	return {};
}
function wg_pub(priv) {
	let p = trim(sh(`echo ${q(priv)} | wg pubkey`));
	return V.wgkey(p) ? p : null;
}
function ovpn_path_ok(f) {
	return type(f) == 'string' && match(f, /^\/etc\/openvpn\/[A-Za-z0-9_.-]{1,64}$/) != null && index(f, '..') < 0;
}

// ═════════════════════════ YÖNTEMLER ═════════════════════════

const methods = {

	// ═════════ Şema tabanlı genel UCI yöntemleri ═════════

	schema: {
		call: function() {
			let out = {};
			for (let cfg in SCHEMA) {
				out[cfg] = { exists: cfg_exists(cfg), types: {} };
				for (let t in SCHEMA[cfg]) out[cfg].types[t] = { named: SCHEMA[cfg][t].named ?? false, opts: SCHEMA[cfg][t].opts };
			}
			return { schema: out };
		}
	},

	cfg_get: {
		args: { config: 'x' },
		call: function(req) {
			let cfg = req.args.config;
			if (type(cfg) != 'string' || !SCHEMA[cfg]) return err('Bu yapılandırmaya erişim yok');
			if (!cfg_exists(cfg)) return { exists: false, sections: [] };
			return { exists: true, sections: filter(sections_of(cfg), s => sdef(cfg, s['.type']) != null) };
		}
	},

	cfg_set: {
		args: { config: 'x', section: 'x', type: 'x', name: 'x', values: {}, remove: [] },
		call: function(req) {
			let a = req.args;
			let cfg = a.config;
			if (type(cfg) != 'string' || !SCHEMA[cfg]) return err('Bu yapılandırmaya erişim yok');
			if (!cfg_exists(cfg)) return err(`${cfg} yapılandırması yok (paket kurulu değil)`);
			let c = uci_();
			c.load(cfg);
			let sec = a.section, stype = a.type;
			if (sec) {
				if (type(sec) != 'string' || !match(sec, /^(@[a-z-]{1,24}\[-?[0-9]{1,3}\]|[A-Za-z0-9_-]{1,40})$/)) return err('Geçersiz bölüm');
				let cur = c.get(cfg, sec);
				if (cur == null) return err('Bölüm bulunamadı');
				stype = cur;
			}
			let def = sdef(cfg, stype);
			if (!def) return err('Bu bölüm türü düzenlenemez');
			let vals = a.values ?? {};
			if (type(vals) != 'object') return err('Geçersiz değerler');
			for (let k in vals) {
				if (!def.opts[k]) return err(`"${k}" ayarı düzenlenemez`);
				let v = vals[k];
				let empty = (v == null || v === '' || (type(v) == 'array' && !length(v)));
				if (!empty && !v_check(def.opts[k], v)) return err(`"${k}": ${OPT_LABEL_ERR} (${type(v) == 'array' ? join(', ', v) : v})`);
			}
			for (let k in (a.remove ?? [])) if (!def.opts[k]) return err(`"${k}" ayarı silinemez`);

			// çapraz kontroller
			if (cfg == 'wireless' && stype == 'wifi-iface') {
				let enc = vals.encryption ?? (sec ? c.get(cfg, sec, 'encryption') : 'none') ?? 'none';
				let key = vals.key ?? (sec ? c.get(cfg, sec, 'key') : null);
				if (enc != 'none' && enc != 'owe' && !psk_ok(key)) return err('Şifre 8–63 karakter olmalı');
				let mode = vals.mode ?? (sec ? c.get(cfg, sec, 'mode') : 'ap') ?? 'ap';
				if (mode == 'ap' && !ssid_ok(vals.ssid ?? (sec ? c.get(cfg, sec, 'ssid') : null))) return err('Ağ adı 1–32 karakter olmalı');
			}
			if (cfg == 'firewall' && stype == 'zone' && vals.name) {
				let dup = false;
				c.foreach('firewall', 'zone', z => { if (z['.name'] != sec && z.name == vals.name) dup = true; });
				if (dup) return err('Bu adla bir bölge zaten var');
			}

			let rb = index(ROLLBACK_CFGS, cfg) >= 0;
			if (rb) rb_snapshot([cfg]);
			if (!sec) {
				if (def.named) {
					if (!V.uci(a.name)) return err('Ad yalnız harf, rakam ve _ içerebilir');
					if (c.get(cfg, a.name) != null) return err('Bu adla bir kayıt zaten var');
					c.set(cfg, a.name, stype);
					sec = a.name;
				} else {
					sec = c.add(cfg, stype);
				}
			}
			for (let k in vals) {
				let v = vals[k];
				if (v == null || v === '' || (type(v) == 'array' && !length(v))) c.delete(cfg, sec, k);
				else c.set(cfg, sec, k, v_norm(def.opts[k], v));
			}
			for (let k in (a.remove ?? [])) c.delete(cfg, sec, k);
			c.commit(cfg);
			let r = cfg_apply([cfg]);
			r.ok = true; r.section = sec;
			return r;
		}
	},

	cfg_del: {
		args: { config: 'x', section: 'x' },
		call: function(req) {
			let cfg = req.args.config, sec = req.args.section;
			if (type(cfg) != 'string' || !SCHEMA[cfg] || !cfg_exists(cfg)) return err('Bu yapılandırmaya erişim yok');
			let c = uci_();
			c.load(cfg);
			let t = (type(sec) == 'string') ? c.get(cfg, sec) : null;
			if (t == null || !sdef(cfg, t)) return err('Bölüm bulunamadı');
			if ((cfg == 'network' && sec == 'loopback') || (cfg == 'firewall' && t == 'defaults'))
				return err('Bu kayıt silinemez');
			if (index(ROLLBACK_CFGS, cfg) >= 0) rb_snapshot([cfg]);
			c.delete(cfg, sec);
			c.commit(cfg);
			let r = cfg_apply([cfg]);
			r.ok = true;
			return r;
		}
	},

	cfg_move: {
		args: { config: 'x', section: 'x', dir: 1 },
		call: function(req) {
			let cfg = req.args.config, sec = req.args.section, dir = int(req.args.dir ?? 0);
			if (type(cfg) != 'string' || !SCHEMA[cfg] || !cfg_exists(cfg)) return err('Bu yapılandırmaya erişim yok');
			let c = uci_();
			c.load(cfg);
			let t = (type(sec) == 'string') ? c.get(cfg, sec) : null;
			if (t == null || !sdef(cfg, t)) return err('Bölüm bulunamadı');
			let all = [];
			c.foreach(cfg, null, s => push(all, s));
			let same = filter(all, s => s['.type'] == t);
			let pos = -1;
			for (let i = 0; i < length(same); i++) if (same[i]['.name'] == sec) pos = i;
			let other = same[pos + (dir < 0 ? -1 : 1)];
			if (!other) return { ok: true };
			if (index(ROLLBACK_CFGS, cfg) >= 0) rb_snapshot([cfg]);
			c.reorder(cfg, sec, other['.index']);
			c.commit(cfg);
			let r = cfg_apply([cfg]);
			r.ok = true;
			return r;
		}
	},

	// ═════════ Gelişmiş ayarlar: tüm /etc/config dosyaları (LuCI'nin uci düzenleyicisi gibi) ═════════

	uci_files: {
		call: function() {
			let out = [];
			for (let n in (lsdir('/etc/config') ?? [])) {
				if (!match(n, RE_CFGNAME)) continue;
				let st = stat('/etc/config/' + n);
				if (st && st.type == 'file') push(out, { name: n, size: st.size, schema: SCHEMA[n] != null });
			}
			return { files: sort(out, (a, b) => (a.name < b.name) ? -1 : 1) };
		}
	},

	uci_show: {
		args: { config: 'x' },
		call: function(req) {
			let cfg = req.args.config;
			if (!uci_cfg_ok(cfg)) return err('Yapılandırma bulunamadı');
			return { config: cfg, sections: sections_of(cfg) };
		}
	},

	uci_edit: {
		args: { config: 'x', section: 'x', type: 'x', name: 'x', set: {}, del: [] },
		call: function(req) {
			let a = req.args, cfg = a.config;
			if (!uci_cfg_ok(cfg)) return err('Yapılandırma bulunamadı');
			let c = uci_();
			c.load(cfg);
			let sec = a.section;
			if (sec != null && (type(sec) != 'string' || !match(sec, RE_SECID) || c.get(cfg, sec) == null)) return err('Bölüm bulunamadı');
			if (sec == null && (type(a.type) != 'string' || !match(a.type, /^[A-Za-z0-9_-]{1,32}$/))) return err('Geçersiz bölüm türü');
			if (sec == null && a.name != null && a.name != '' && !V.uci(a.name)) return err('Ad yalnız harf, rakam ve _ içerebilir');
			if (sec == null && a.name && c.get(cfg, a.name) != null) return err('Bu adla bir kayıt zaten var');
			let set = a.set ?? {};
			if (type(set) != 'object') return err('Geçersiz değerler');
			for (let k in set) {
				if (!match(k, RE_OPTNAME)) return err(`Geçersiz ayar adı: ${k}`);
				let v = set[k];
				let items = (type(v) == 'array') ? v : [v];
				for (let x in items) {
					if (type(x) != 'string' && type(x) != 'int' && type(x) != 'bool') return err(`"${k}": geçersiz değer`);
					if (length('' + x) > 4096 || index('' + x, '\n') >= 0) return err(`"${k}": değer tek satır ve en fazla 4096 karakter olmalı`);
				}
			}
			for (let k in (a.del ?? [])) if (type(k) != 'string' || !match(k, RE_OPTNAME)) return err(`Geçersiz ayar adı: ${k}`);
			if (index(ROLLBACK_CFGS, cfg) >= 0) rb_snapshot([cfg]);
			if (sec == null) {
				if (a.name) { c.set(cfg, a.name, a.type); sec = a.name; }
				else sec = c.add(cfg, a.type);
			}
			for (let k in set) {
				let v = set[k];
				if (type(v) == 'array') c.set(cfg, sec, k, map(v, x => '' + x));
				else if (v === '' || v == null) c.delete(cfg, sec, k);
				else c.set(cfg, sec, k, '' + v);
			}
			for (let k in (a.del ?? [])) c.delete(cfg, sec, k);
			c.commit(cfg);
			let r = uci_apply(cfg);
			r.ok = true; r.section = sec;
			return r;
		}
	},

	uci_delsec: {
		args: { config: 'x', section: 'x' },
		call: function(req) {
			let cfg = req.args.config, sec = req.args.section;
			if (!uci_cfg_ok(cfg)) return err('Yapılandırma bulunamadı');
			let c = uci_();
			c.load(cfg);
			if (type(sec) != 'string' || !match(sec, RE_SECID) || c.get(cfg, sec) == null) return err('Bölüm bulunamadı');
			if ((cfg == 'network' && sec == 'loopback') || (cfg == 'rpcd' && c.get(cfg, sec) == 'login') || (cfg == 'uhttpd' && sec == 'main'))
				return err('Bu kayıt silinemez');
			if (index(ROLLBACK_CFGS, cfg) >= 0) rb_snapshot([cfg]);
			c.delete(cfg, sec);
			c.commit(cfg);
			let r = uci_apply(cfg);
			r.ok = true;
			return r;
		}
	},

	// ═════════ WireGuard ═════════

	wg_keygen: {
		args: { psk: false },
		call: function(req) {
			if (!access('/usr/bin/wg')) return err('wireguard-tools kurulu değil');
			if (req.args.psk) {
				let k = trim(sh('wg genpsk'));
				return V.wgkey(k) ? { psk: k } : err('Anahtar üretilemedi');
			}
			let priv = trim(sh('wg genkey'));
			let pub = wg_pub(priv);
			if (!V.wgkey(priv) || !pub) return err('Anahtar üretilemedi');
			return { private_key: priv, public_key: pub };
		}
	},

	wg_pubkey: {
		args: { key: 'x' },
		call: function(req) {
			if (!V.wgkey(req.args.key)) return err('Geçersiz anahtar');
			let p = wg_pub(req.args.key);
			return p ? { public_key: p } : err('Açık anahtar hesaplanamadı');
		}
	},

	wg_list: {
		call: function() {
			let c = uci_();
			c.load('network');
			let st = {};
			for (let l in lines(sh('wg show all dump'))) {
				let f = split(l, '\t');
				if (length(f) == 5) st[f[0]] = { public_key: f[2], listen_port: int(f[3]), peers: {} };
				else if (length(f) == 9 && st[f[0]])
					st[f[0]].peers[f[1]] = { endpoint: f[3] == '(none)' ? null : f[3], handshake: int(f[5]), rx: int(f[6]), tx: int(f[7]) };
			}
			let zones = {};
			c.foreach('firewall', 'zone', z => { for (let n in uci_list(z.network)) zones[n] = z.name; });
			let ifs = [];
			let dump = {};
			for (let i in ((ucall('network.interface', 'dump') ?? {}).interface ?? [])) dump[i.interface] = i;
			c.foreach('network', 'interface', s => {
				if (s.proto != 'wireguard') return;
				let n = s['.name'];
				let peers = [];
				c.foreach('network', 'wireguard_' + n, p => {
					let o = {};
					for (let k in p) if (k != 'private_key') o[k] = p[k];
					o.has_private_key = p.private_key ? true : false;
					o.status = st[n]?.peers?.[p.public_key] ?? null;
					push(peers, o);
				});
				push(ifs, { name: n, listen_port: s.listen_port ?? null, addresses: uci_list(s.addresses), disabled: s.disabled == '1' || s.auto == '0',
				            public_key: st[n]?.public_key ?? (V.wgkey(s.private_key) ? wg_pub(s.private_key) : null),
				            up: dump[n]?.up ?? false, zone: zones[n] ?? null, mtu: s.mtu ?? null, peers });
			});
			return { ifaces: ifs, zones: map(filter(sections_of('firewall'), z => z['.type'] == 'zone'), z => z.name) };
		}
	},

	wg_create: {
		args: { name: 'x', private_key: 'x', listen_port: 51820, addresses: [], zone: 'x', open_port: false },
		call: function(req) {
			let a = req.args;
			if (!V.uci(a.name) || length(a.name) > 12) return err('Arayüz adı en fazla 12 harf/rakam/_ olmalı');
			if (!V.wgkey(a.private_key)) return err('Geçersiz gizli anahtar');
			if (!V.int(a.listen_port, 1, 65535)) return err('Port 1–65535 olmalı');
			let addrs = a.addresses ?? [];
			if (type(addrs) != 'array' || !length(addrs)) return err('En az bir arayüz adresi girin (ör. 10.0.0.1/24)');
			for (let x in addrs) if (!V.ipany(x)) return err(`Geçersiz adres: ${x}`);
			let c = uci_();
			c.load('network'); c.load('firewall');
			if (c.get('network', a.name) != null) return err('Bu adla bir arayüz zaten var');
			let zsec = null;
			if (a.zone) {
				c.foreach('firewall', 'zone', z => { if (z.name == a.zone) zsec = z['.name']; });
				if (!zsec) return err('Güvenlik duvarı bölgesi bulunamadı');
			}
			rb_snapshot(['network', 'firewall']);
			c.set('network', a.name, 'interface');
			c.set('network', a.name, 'proto', 'wireguard');
			c.set('network', a.name, 'private_key', a.private_key);
			c.set('network', a.name, 'listen_port', '' + int(a.listen_port));
			c.set('network', a.name, 'addresses', addrs);
			if (zsec) {
				let nets = uci_list(c.get('firewall', zsec, 'network'));
				push(nets, a.name);
				c.set('firewall', zsec, 'network', nets);
			}
			if (bool(a.open_port)) {
				let r = c.add('firewall', 'rule');
				c.set('firewall', r, 'name', 'Allow-WireGuard-' + a.name);
				c.set('firewall', r, 'src', 'wan');
				c.set('firewall', r, 'proto', 'udp');
				c.set('firewall', r, 'dest_port', '' + int(a.listen_port));
				c.set('firewall', r, 'target', 'ACCEPT');
			}
			c.commit('network'); c.commit('firewall');
			let r = rb_arm(['network', 'firewall']);
			r.ok = true;
			return r;
		}
	},

	wg_delete: {
		args: { name: 'x' },
		call: function(req) {
			let n = req.args.name;
			let c = uci_();
			c.load('network'); c.load('firewall');
			if (!V.uci(n) || c.get('network', n, 'proto') != 'wireguard') return err('WireGuard arayüzü bulunamadı');
			rb_snapshot(['network', 'firewall']);
			let del = [];
			c.foreach('network', 'wireguard_' + n, p => push(del, p['.name']));
			for (let s in del) c.delete('network', s);
			c.delete('network', n);
			c.foreach('firewall', 'zone', z => {
				let nets = uci_list(z.network);
				if (index(nets, n) >= 0) c.set('firewall', z['.name'], 'network', filter(nets, x => x != n));
			});
			let rules = [];
			c.foreach('firewall', 'rule', r => { if (r.name == 'Allow-WireGuard-' + n) push(rules, r['.name']); });
			for (let s in rules) c.delete('firewall', s);
			c.commit('network'); c.commit('firewall');
			let r = rb_arm(['network', 'firewall']);
			r.ok = true;
			return r;
		}
	},

	// İstemci (telefon/PC) için hazır .conf
	wg_conf: {
		args: { iface: 'x', peer: 'x', endpoint: 'x', allowed: 'x' },
		call: function(req) {
			let a = req.args;
			let c = uci_();
			c.load('network');
			if (!V.uci(a.iface) || c.get('network', a.iface, 'proto') != 'wireguard') return err('WireGuard arayüzü bulunamadı');
			if (type(a.peer) != 'string' || !match(a.peer, RE_SECID) || c.get('network', a.peer) != 'wireguard_' + a.iface) return err('Eş bulunamadı');
			let ik = c.get('network', a.iface, 'private_key');
			let spub = V.wgkey(ik) ? wg_pub(ik) : null;
			if (!spub) return err('Arayüzün gizli anahtarı yok');
			let p = c.get_all('network', a.peer);
			let port = c.get('network', a.iface, 'listen_port') ?? '51820';
			let guess = null;
			c.load('ddns');
			c.foreach('ddns', 'service', s => { if (!guess && s.enabled == '1' && s.lookup_host) guess = s.lookup_host; });
			if (!guess) guess = iface_status('wan')?.['ipv4-address']?.[0]?.address;
			let host = a.endpoint ?? guess ?? '';
			if (host != '' && !is_host(host) && !V.ip4(host) && !V.ip6(host)) return err('Geçersiz sunucu adresi');
			let allowed = a.allowed ?? '0.0.0.0/0, ::/0';
			for (let x in split(allowed, /[ ,]+/)) if (x != '' && !V.ipany(x)) return err(`Geçersiz izinli IP: ${x}`);
			let dns = split(uci_list(c.get('network', a.iface, 'addresses'))[0] ?? '', '/')[0];
			let addr = filter(uci_list(p.allowed_ips), x => match(x, /\/(32|128)$/));
			let t = '[Interface]\n';
			t += 'PrivateKey = ' + (p.private_key ?? '<istemcinin gizli anahtarı>') + '\n';
			if (length(addr)) t += 'Address = ' + join(', ', addr) + '\n';
			if (dns) t += 'DNS = ' + dns + '\n';
			t += '\n[Peer]\nPublicKey = ' + spub + '\n';
			if (p.preshared_key) t += 'PresharedKey = ' + p.preshared_key + '\n';
			t += 'AllowedIPs = ' + allowed + '\n';
			if (host != '') t += 'Endpoint = ' + (index(host, ':') >= 0 ? '[' + host + ']' : host) + ':' + port + '\n';
			if (p.persistent_keepalive && p.persistent_keepalive != '0') t += 'PersistentKeepalive = ' + p.persistent_keepalive + '\n';
			let nm = replace(p.description ?? a.peer, /[^A-Za-z0-9_-]/g, '_');
			return { name: substr(nm, 0, 15) + '.conf', text: t, endpoint: host, endpoint_guess: guess, has_private_key: p.private_key ? true : false };
		}
	},

	// ═════════ OpenVPN ═════════

	ovpn_list: {
		call: function() {
			let c = uci_();
			c.load('openvpn');
			let run = {};
			let sl = ucall('service', 'list', { name: 'openvpn' }) ?? {};
			for (let i in (sl.openvpn?.instances ?? {})) run[i] = sl.openvpn.instances[i].running ?? false;
			let out = [];
			c.foreach('openvpn', 'openvpn', s => {
				let n = s['.name'];
				push(out, { name: n, enabled: s.enabled == '1', config: s.config ?? null, inline: !s.config,
				            file_ok: s.config ? (access(s.config) ? true : false) : null, editable: s.config ? ovpn_path_ok(s.config) : false,
				            running: run[n] ?? false, mode: s.config ? null : (s.client == '1' ? 'client' : (s.server ? 'server' : null)) });
			});
			return { instances: out };
		}
	},

	ovpn_import: {
		args: { name: 'x', text: 'x', username: 'x', password: 'x' },
		call: function(req) {
			let a = req.args;
			if (!V.uci(a.name)) return err('Ad yalnız harf, rakam ve _ içerebilir');
			if (type(a.text) != 'string' || !length(a.text) || length(a.text) > 262144) return err('Yapılandırma dosyası boş ya da çok büyük (en fazla 256 KB)');
			if (!match(a.text, /(^|\n)[ \t]*(client|remote|dev)[ \t\r\n]/)) return err('Bu bir OpenVPN yapılandırması gibi görünmüyor');
			let c = uci_();
			c.load('openvpn');
			if (c.get('openvpn', a.name) != null) return err('Bu adla bir kayıt zaten var');
			let base = '/etc/openvpn/' + a.name;
			let text = replace(a.text, /\r/g, '');
			let needs = match(text, /(^|\n)[ \t]*auth-user-pass[ \t]*(\n|$)/) != null;
			if (needs) {
				if (type(a.username) != 'string' || a.username == '' || type(a.password) != 'string' || a.password == '')
					return { needs_auth: true };
				if (index(a.username, '\n') >= 0 || index(a.password, '\n') >= 0) return err('Kullanıcı adı ve parola tek satır olmalı');
				mkdir('/etc/openvpn');
				writefile(base + '.auth', a.username + '\n' + a.password + '\n');
				chmod(base + '.auth', 0o600);
				text = replace(text, /(^|\n)[ \t]*auth-user-pass[ \t]*(\n|$)/, '$1auth-user-pass ' + base + '.auth$2');
			}
			mkdir('/etc/openvpn');
			writefile(base + '.ovpn', text);
			chmod(base + '.ovpn', 0o600);
			c.set('openvpn', a.name, 'openvpn');
			c.set('openvpn', a.name, 'config', base + '.ovpn');
			c.set('openvpn', a.name, 'enabled', '1');
			c.commit('openvpn');
			bg(RELOAD.openvpn);
			return { ok: true, auth: needs };
		}
	},

	ovpn_file: {
		args: { name: 'x', text: 'x' },
		call: function(req) {
			let a = req.args;
			let c = uci_();
			c.load('openvpn');
			let f = V.uci(a.name) ? c.get('openvpn', a.name, 'config') : null;
			if (!f || !ovpn_path_ok(f)) return err('Bu kaydın düzenlenebilir bir dosyası yok');
			if (a.text == null) return { name: a.name, path: f, text: readfile(f) ?? '' };
			if (type(a.text) != 'string' || length(a.text) > 262144) return err('Dosya çok büyük (en fazla 256 KB)');
			writefile(f, replace(a.text, /\r/g, ''));
			bg(RELOAD.openvpn);
			return { ok: true };
		}
	},

	ovpn_delete: {
		args: { name: 'x' },
		call: function(req) {
			let n = req.args.name;
			let c = uci_();
			c.load('openvpn');
			if (!V.uci(n) || c.get('openvpn', n) != 'openvpn') return err('Kayıt bulunamadı');
			let f = c.get('openvpn', n, 'config');
			c.delete('openvpn', n);
			c.commit('openvpn');
			if (f == '/etc/openvpn/' + n + '.ovpn') { unlink(f); unlink('/etc/openvpn/' + n + '.auth'); }
			bg(RELOAD.openvpn);
			return { ok: true };
		}
	},

	// ═════════ DDNS ═════════

	ddns_status: {
		call: function() {
			let c = uci_();
			c.load('ddns');
			let rundir = c.get('ddns', 'global', 'ddns_rundir') ?? '/var/run/ddns';
			let out = [];
			c.foreach('ddns', 'service', s => {
				let n = s['.name'];
				let pid = rdint(`${rundir}/${n}.pid`);
				push(out, { name: n, ip: rd(`${rundir}/${n}.ip`), updated: rdint(`${rundir}/${n}.update`),
				            running: (pid && access(`/proc/${pid}`)) ? true : false });
			});
			let prov = {};
			for (let d in ['/usr/share/ddns/default', '/usr/share/ddns/custom'])
				for (let f in (glob(d + '/*.json') ?? [])) prov[replace(substr(f, length(d) + 1), /\.json$/, '')] = true;
			for (let l in lines(readfile('/usr/share/ddns/list') ?? readfile('/usr/share/ddns/services') ?? '')) {
				let m = match(l, /^"?([A-Za-z0-9._-]+)"?/);
				if (m && substr(l, 0, 1) != '#') prov[m[1]] = true;
			}
			return { services: out, providers: sort(keys(prov)) };
		}
	},

	ddns_log: {
		args: { name: 'x' },
		call: function(req) {
			let c = uci_();
			c.load('ddns');
			let n = req.args.name;
			if (!V.uci(n) || c.get('ddns', n) != 'service') return err('Kayıt bulunamadı');
			let dir = c.get('ddns', 'global', 'ddns_logdir') ?? '/var/log/ddns';
			let t = readfile(`${dir}/${n}.log`);
			if (t == null) return { lines: [] };
			let l = lines(t);
			return { lines: slice(l, length(l) > 200 ? length(l) - 200 : 0) };
		}
	},

	// ═════════ UPnP ═════════

	upnp_status: {
		call: function() {
			let c = uci_();
			c.load('upnpd');
			let lf = null;
			c.foreach('upnpd', 'upnpd', s => { lf = s.upnp_lease_file ?? lf; });
			if (!lf) lf = "/var/run/miniupnpd.leases";
			let rules = [];
			for (let l in lines(readfile(lf) ?? '')) {
				let f = split(l, ':');
				if (length(f) < 5) continue;
				push(rules, { proto: f[0], ext_port: int(f[1]), int_addr: f[2], int_port: int(f[3]), expires: int(f[4]),
				              desc: join(':', slice(f, 5)) });
			}
			let sl = ucall('service', 'list', { name: 'miniupnpd' }) ?? {};
			let run = false;
			for (let i in (sl.miniupnpd?.instances ?? {})) if (sl.miniupnpd.instances[i].running) run = true;
			return { running: run, rules, now: time() };
		}
	},

	// ═════════ Ağ ═════════

	iface_list: {
		call: function() {
			let dump = ucall('network.interface', 'dump') ?? {};
			let st = {};
			for (let i in (dump.interface ?? [])) st[i.interface] = i;
			let zones = {};
			uci_().foreach('firewall', 'zone', z => {
				let nets = z.network ?? [];
				if (type(nets) == 'string') nets = split(nets, ' ');
				for (let n in nets) zones[n] = z.name;
			});
			let out = [];
			for (let s in sections_of('network')) {
				if (s['.type'] != 'interface') continue;
				let x = st[s['.name']] ?? {};
				let dev = x.l3_device ?? x.device;
				push(out, { name: s['.name'], config: s, up: x.up ?? false, pending: x.pending ?? false, uptime: x.uptime ?? 0,
				            device: dev, ipv4: map(x['ipv4-address'] ?? [], a => `${a.address}/${a.mask}`),
				            ipv6: map(x['ipv6-address'] ?? [], a => `${a.address}/${a.mask}`),
				            ipv6prefix: map(x['ipv6-prefix-assignment'] ?? [], a => `${a.address}/${a.mask}`),
				            dns: x['dns-server'] ?? [], error: x.errors?.[0]?.code ?? null,
				            zone: zones[s['.name']] ?? null, stats: netstat(dev) });
			}
			let devs = [];
			let dstat = ucall('network.device', 'status') ?? {};
			for (let n in dstat) push(devs, { name: n, type: dstat[n].type, devtype: dstat[n].devtype, up: dstat[n].up, carrier: dstat[n].carrier });
			return { interfaces: out, devices: sort(devs, (a, b) => a.name < b.name ? -1 : 1) };
		}
	},

	iface_action: {
		args: { name: 'x', action: 'x' },
		call: function(req) {
			let n = req.args.name, a = req.args.action;
			if (!V.uci(n) || index(ub().list() ?? [], 'network.interface.' + n) < 0) return err('Arabirim bulunamadı');
			if (a == 'up' || a == 'reconnect') ucall('network.interface.' + n, 'up');
			else if (a == 'down') ucall('network.interface.' + n, 'down');
			else return err('Geçersiz işlem');
			return { ok: true };
		}
	},

	net_tables: {
		call: function() {
			let r4 = lines(sh('ip -4 route show table all'));
			let r6 = lines(sh('ip -6 route show table all'));
			let n6 = [];
			for (let l in lines(sh('ip -6 neigh show'))) {
				let m = match(l, /^([0-9a-fA-F:.]+) dev ([^ ]+)( lladdr ([0-9a-f:]+))?.* ([A-Z]+)$/);
				if (m) push(n6, { ip: m[1], dev: m[2], mac: m[4] ?? '', state: m[5] });
			}
			let ct = [];
			let total = 0;
			for (let l in lines(readfile('/proc/net/nf_conntrack'))) {
				total++;
				if (length(ct) >= 300) continue;
				let f = split(trim(l), /[ \t]+/);
				let e = { family: f[0], proto: f[2] };
				for (let x in f) {
					let kv = match(x, /^(src|dst|sport|dport|bytes|packets)=(.*)$/);
					if (kv && e[kv[1]] == null) e[kv[1]] = kv[2];
				}
				if (index(f, '[ASSURED]') >= 0) e.assured = true;
				push(ct, e);
			}
			return { routes4: r4, routes6: r6, arp: arp(), neigh6: n6, conntrack: ct, conntrack_total: total };
		}
	},

	// ═════════ Kablosuz ═════════

	wifi_join: {
		args: { radio: 'x', ssid: 'x', bssid: 'x', encryption: 'x', key: 'x' },
		call: function(req) {
			let a = req.args;
			let c = uci_();
			if (c.get('wireless', a.radio) != 'wifi-device') return err('Radyo bulunamadı');
			if (!ssid_ok(a.ssid)) return err('Ağ adı geçersiz');
			let enc = a.encryption ?? 'psk2';
			if (index(ENC_ALL, enc) < 0) return err('Geçersiz şifreleme');
			if (enc != 'none' && enc != 'owe' && !psk_ok(a.key)) return err('Şifre 8–63 karakter olmalı');
			if (a.bssid && !is_mac(a.bssid)) return err('Geçersiz BSSID');
			rb_snapshot(['network', 'firewall', 'wireless']);
			if (c.get('network', 'wwan') == null) {
				c.set('network', 'wwan', 'interface');
				c.set('network', 'wwan', 'proto', 'dhcp');
			}
			c.foreach('firewall', 'zone', z => {
				if (z.name != 'wan') return;
				let nets = z.network ?? [];
				if (type(nets) == 'string') nets = split(nets, ' ');
				if (index(nets, 'wwan') < 0) { push(nets, 'wwan'); c.set('firewall', z['.name'], 'network', nets); }
			});
			let sec = 'hx21_sta_' + a.radio;
			c.set('wireless', sec, 'wifi-iface');
			c.set('wireless', sec, 'device', a.radio);
			c.set('wireless', sec, 'mode', 'sta');
			c.set('wireless', sec, 'network', 'wwan');
			c.set('wireless', sec, 'ssid', a.ssid);
			c.set('wireless', sec, 'encryption', enc);
			if (enc != 'none' && enc != 'owe') c.set('wireless', sec, 'key', a.key); else c.delete('wireless', sec, 'key');
			if (a.bssid) c.set('wireless', sec, 'bssid', lc(a.bssid)); else c.delete('wireless', sec, 'bssid');
			c.delete('wireless', sec, 'disabled');
			for (let x in ['network', 'firewall', 'wireless']) c.commit(x);
			let r = rb_arm(['network', 'firewall', 'wireless']);
			r.ok = true; r.section = sec;
			return r;
		}
	},

	rt_wireless: {
		call: function(req) {
			let ifs = [];
			let wl = ucall('network.wireless', 'status') ?? {};
			for (let r in wl) for (let i in (wl[r].interfaces ?? [])) if (i.ifname) push(ifs, { ifname: i.ifname, radio: r, ssid: i.config?.ssid, band: wl[r].config?.band });
			if (!length(ifs) || index(ub().list() ?? [], 'iwinfo') < 0) return { time: time(), ifaces: ifs };
			return iwinfo_async(req, map(ifs, x => ['info', { device: x.ifname }]), function(res) {
				for (let k = 0; k < length(ifs); k++) {
					let i = res[k];
					if (i) { ifs[k].signal = i.signal; ifs[k].noise = i.noise; ifs[k].bitrate = i.bitrate; ifs[k].quality = i.quality; ifs[k].quality_max = i.quality_max; ifs[k].channel = i.channel; }
				}
				return { time: time(), ifaces: ifs };
			});
		}
	},

	// Gerçek zamanlı grafikler için hafif örnek
	rt_system: {
		call: function() {
			let l = split(rd('/proc/loadavg') ?? '0 0 0', ' ');
			return { time: time(), load: [ +l[0], +l[1], +l[2] ], cpu: cpustat(), mem: meminfo(),
			         conntrack: { count: rdint('/proc/sys/net/netfilter/nf_conntrack_count') ?? 0,
			                      max: rdint('/proc/sys/net/netfilter/nf_conntrack_max') ?? 0 } };
		}
	},

	adblock_status: {
		call: function() {
			let sl = ucall('service', 'list', { name: 'adblock-fast' }) ?? {};
			let svc = sl['adblock-fast'] ?? {};
			let data = svc.data ?? {};
			let running = false;
			for (let i in (svc.instances ?? {})) { if (svc.instances[i].running) running = true; data = svc.instances[i].data ?? data; }
			let st = data['adblock-fast'] ?? data;
			return { installed: access('/etc/init.d/adblock-fast') ? true : false,
			         enabled: length(glob('/etc/rc.d/S??adblock-fast') ?? []) > 0,
			         running, status: st.status ?? null, message: st.message ?? null, stats: st.stats ?? null };
		}
	},

	// ═════════ Sistem ═════════

	processes: {
		call: function() {
			let out = [];
			let pagekb = 4;
			for (let pid in (lsdir('/proc') ?? [])) {
				if (!match(pid, /^[0-9]+$/)) continue;
				let st = readfile(`/proc/${pid}/stat`);
				if (!st) continue;
				let m = match(st, /^[0-9]+ \((.*)\) ([A-Z]) ([0-9-]+) (.*)$/s);
				if (!m) continue;
				let rest = split(m[4], ' ');
				// cmdline argümanları NUL ile ayrılır
				let cmd = join(' ', split(readfile(`/proc/${pid}/cmdline`) ?? '', '\u0000'));
				// stat alanları (ppid'den sonra): [9]=utime [10]=stime [19]=rss (sayfa)
				let ut = int(rest[9] ?? 0), stt = int(rest[10] ?? 0), rss = int(rest[19] ?? 0);
				push(out, { pid: int(pid), name: m[1], state: m[2], ppid: int(m[3]),
				            cpu: (ut + stt) || 0, rss: (rss * pagekb * 1024) || 0,
				            cmd: trim(cmd) || `[${m[1]}]` });
			}
			return { time: time(), total: cpustat().total, cpus: cpucount(), mem: meminfo().total, processes: out };
		}
	},

	proc_kill: {
		args: { pid: 1, signal: 15 },
		call: function(req) {
			let pid = int(req.args.pid), sig = int(req.args.signal ?? 15);
			if (pid <= 1 || !access(`/proc/${pid}`)) return err('Süreç bulunamadı');
			if (index([1, 9, 15, 19, 18], sig) < 0) return err('Geçersiz sinyal');
			return { ok: system(`kill -${sig} ${pid} 2>/dev/null`) == 0 };
		}
	},

	storage: {
		call: function() {
			let df = [];
			for (let x in lines(sh('df -k'))) {
				let f = split(trim(x), /[ \t]+/);
				if (length(f) >= 6 && f[0] != 'Filesystem')
					push(df, { fs: f[0], total: int(f[1]) * 1024, used: int(f[2]) * 1024, avail: int(f[3]) * 1024, mount: f[5] });
			}
			let blocks = [];
			if (access('/sbin/block')) {
				for (let l in lines(sh('block info'))) {
					let m = match(l, /^([^:]+):(.*)$/);
					if (!m) continue;
					let b = { device: m[1] };
					for (let kv in (match(m[2], /[A-Z_]+="[^"]*"/g) ?? [])) {
						let p = match(kv[0], /^([A-Z_]+)="(.*)"$/);
						if (p) b[lc(p[1])] = p[2];
					}
					push(blocks, b);
				}
			}
			let swaps = slice(lines(readfile('/proc/swaps')), 1);
			return { df, blocks, swaps, block: access('/sbin/block') ? true : false };
		}
	},

	block_mount: {
		call: function(req) {
			if (!access('/sbin/block')) return err('block-mount paketi kurulu değil');
			return sh_async(req, 'block umount; block mount', (out, code) => ({ ok: code == 0, output: out }));
		}
	},

	file_get: {
		args: { name: 'x' },
		call: function(req) {
			let f = EDIT_FILES[req.args.name];
			if (!f) return err('Bu dosyaya erişim yok');
			return { name: req.args.name, path: f.path, text: readfile(f.path) ?? '' };
		}
	},

	file_set: {
		args: { name: 'x', text: 'x' },
		call: function(req) {
			let f = EDIT_FILES[req.args.name];
			if (!f) return err('Bu dosyaya erişim yok');
			let t = req.args.text;
			if (type(t) != 'string' || length(t) > 65536) return err('Metin çok uzun');
			t = replace(t, '\r\n', '\n');
			if (substr(t, -1) != '\n' && length(t)) t += '\n';
			if (f.check) { let e = f.check(t); if (e) return err(e); }
			writefile(f.path, t);
			if (f.mode) system(`chmod ${f.mode} ${f.path}`);
			if (f.after) bg(f.after);
			return { ok: true };
		}
	},

	leds_info: {
		call: function() {
			let out = [];
			for (let n in (lsdir('/sys/class/leds') ?? [])) {
				let trig = rd(`/sys/class/leds/${n}/trigger`) ?? '';
				let cur = match(trig, /\[([^\]]+)\]/);
				push(out, { name: n, trigger: cur ? cur[1] : 'none',
				            triggers: map(split(trig, ' '), x => replace(replace(x, '[', ''), ']', '')),
				            brightness: rdint(`/sys/class/leds/${n}/brightness`) ?? 0 });
			}
			return { leds: sort(out, (a, b) => a.name < b.name ? -1 : 1) };
		}
	},

	pkg_list: {
		args: { query: 'x', available: false, limit: 200 },
		call: function(req) {
			let qs = req.args.query ?? '';
			if (type(qs) != 'string' || (qs != '' && !match(qs, /^[A-Za-z0-9._+-]{1,40}$/))) return err('Geçersiz arama');
			let inst = installed_pkgs();
			if (!bool(req.args.available)) {
				let out = [];
				for (let n in sort(keys(inst))) if (qs == '' || index(n, qs) >= 0) push(out, { name: n, version: inst[n], installed: true });
				return { packages: slice(out, 0, 400), total: length(keys(inst)), protected: PROTECTED_PKGS };
			}
			if (length(qs) < 2) return err('Aramak için en az 2 harf yazın');
			let out = [];
			let raw = PKG == 'apk' ? sh(`apk list -a 2>/dev/null | grep -F -i ${q(qs)} | head -n 400`)
			                       : sh(`opkg list 2>/dev/null | grep -F -i ${q(qs)} | head -n 400`);
			let seen = {};
			for (let l in lines(raw)) {
				let name, ver, desc = '';
				if (PKG == 'apk') {
					let m = match(l, /^([^ ]+)-([0-9][^ -]*-r[0-9]+) /);
					if (!m) continue;
					name = m[1]; ver = m[2];
				} else {
					let m = match(l, /^([^ ]+) - ([^ ]+)( - (.*))?$/);
					if (!m) continue;
					name = m[1]; ver = m[2]; desc = m[4] ?? '';
				}
				if (seen[name]) continue;
				seen[name] = true;
				let ln = lc(name), lq = lc(qs);
				let rank = ln == lq ? 0 : (substr(ln, 0, length(lq)) == lq ? 1 : (index(ln, lq) >= 0 ? 2 : 3));
				push(out, { name, version: ver, desc, rank, installed: inst[name] != null, installed_version: inst[name] });
			}
			// otomatik tamamlama sırası: tam eşleşme, baştan eşleşme, içinde geçen, yalnız açıklamada geçen
			out = sort(out, (a, b) => a.rank != b.rank ? a.rank - b.rank : (a.name < b.name ? -1 : 1));
			let lim = int(req.args.limit ?? 200);
			if (lim < 1 || lim > 200) lim = 200;
			let age = pkg_lists_age();
			return { packages: slice(out, 0, lim), lists: age != null, lists_age: age,
			         hint: length(out) ? null : 'Sonuç yok. Paket listesi güncel değilse önce "Listeyi güncelle"ye basın.' };
		}
	},

	// Kurulu paketlerden güncellemesi olanlar
	pkg_upgradable: {
		call: function(req) {
			let inst = installed_pkgs();
			let cmd = PKG == 'apk' ? 'apk list -u 2>/dev/null' : 'opkg list-upgradable 2>/dev/null';
			return sh_async(req, cmd, function(out) {
				let list = [];
				for (let l in lines(out)) {
					let name, ver, from;
					if (PKG == 'apk') {
						let m = match(l, /^([^ ]+)-([0-9][^ ]*-r[0-9]+) .*\[upgradable from: ([^\]]+)\]/);
						if (!m) continue;
						name = m[1]; ver = m[2];
						from = inst[name] ?? replace(m[3], name + '-', '');
					} else {
						let m = match(l, /^([^ ]+) - ([^ ]+) - ([^ ]+)$/);
						if (!m) continue;
						name = m[1]; from = m[2]; ver = m[3];
					}
					push(list, { name, version: ver, installed_version: from, risky: pkg_risky(name) });
				}
				return { packages: sort(list, (a, b) => a.name < b.name ? -1 : 1), lists: pkg_lists_age() != null, lists_age: pkg_lists_age() };
			});
		}
	},

	// Tek paketin açıklaması ve boyutu (kurulum onayında gösterilir)
	pkg_info: {
		args: { name: 'x' },
		call: function(req) {
			let n = req.args.name;
			if (type(n) != 'string' || !match(n, /^[A-Za-z0-9._+-]{1,64}$/)) return err('Geçersiz paket adı');
			let cmd = PKG == 'apk' ? `apk info -d -s ${n} 2>/dev/null` : `opkg info ${n} 2>/dev/null`;
			return sh_async(req, cmd, function(out) {
				let desc = '', size = null;
				if (PKG == 'apk') {
					let sec = '';
					for (let l in lines(out)) {
						if (match(l, / description:$/)) { sec = 'd'; continue; }
						if (match(l, / installed size:$/)) { sec = 's'; continue; }
						if (trim(l) == '') { sec = ''; continue; }
						if (sec == 'd') desc = desc ? desc + ' ' + trim(l) : trim(l);
						if (sec == 's' && size == null) size = trim(l);
					}
				} else {
					let m = match(out, /Description: ([^\n]*)/); if (m) desc = m[1];
					let z = match(out, /Size: ([0-9]+)/); if (z) size = z[1] + ' B';
				}
				return { name: n, desc, size, risky: pkg_risky(n), protected: index(PROTECTED_PKGS, n) >= 0 };
			});
		}
	},

	job_start: {
		args: { kind: 'x', name: 'x', keep: true },
		call: function(req) {
			let a = req.args, cmd;
			let pkg = a.name;
			let pkgok = type(pkg) == 'string' && match(pkg, /^[A-Za-z0-9._+-]{1,64}$/);
			if (a.kind == 'pkg_update') cmd = (PKG == 'apk' ? 'apk update' : 'opkg update') + ' && date +%s > /tmp/hx21-pkg-lists';
			else if (a.kind == 'pkg_upgrade') {
				if (!pkgok) return err('Geçersiz paket adı');
				cmd = PKG == 'apk' ? `apk add -u ${pkg}` : `opkg upgrade ${pkg}`;
			}
			else if (a.kind == 'pkg_install') {
				if (!pkgok) return err('Geçersiz paket adı');
				cmd = PKG == 'apk' ? `apk add ${pkg}` : `opkg install ${pkg}`;
			} else if (a.kind == 'pkg_remove') {
				if (!pkgok) return err('Geçersiz paket adı');
				if (index(PROTECTED_PKGS, pkg) >= 0) return err(`${pkg} panelin ya da sistemin çalışması için gerekli, kaldırılamaz`);
				cmd = PKG == 'apk' ? `apk del ${pkg}` : `opkg remove ${pkg}`;
			} else if (a.kind == 'fw_flash') {
				if (!access(FW_FILE)) return err('Önce firmware dosyasını yükleyin');
				cmd = `sleep 2; sysupgrade ${bool(a.keep ?? true) ? '' : '-n '}${FW_FILE}`;
			} else return err('Geçersiz iş');
			mkdir(JOB_DIR);
			let id = sprintf('%d%03d', time(), ++_job % 1000);
			writefile(`${JOB_DIR}/${id}.cmd`, a.kind + (pkgok ? ' ' + pkg : ''));
			system(`( ( ${cmd} ) >${JOB_DIR}/${id}.log 2>&1; echo $? >${JOB_DIR}/${id}.rc ) >/dev/null 2>&1 &`);
			return { ok: true, id };
		}
	},

	job_status: {
		args: { id: 'x' },
		call: function(req) {
			let id = req.args.id;
			if (type(id) != 'string' || !match(id, /^[0-9]{1,20}$/)) return err('Geçersiz iş');
			if (!access(`${JOB_DIR}/${id}.cmd`)) return err('İş bulunamadı');
			let log = readfile(`${JOB_DIR}/${id}.log`) ?? '';
			if (length(log) > 16384) log = '…\n' + substr(log, -16384);
			let rc = rd(`${JOB_DIR}/${id}.rc`);
			return { id, running: rc == null, rc: rc == null ? null : int(rc), log };
		}
	},

	fw_check: {
		call: function(req) {
			let st = stat(FW_FILE);
			if (!st) return err('Firmware dosyası yüklenmemiş');
			return sh_async(req, `sha256sum ${FW_FILE}; sysupgrade -T ${FW_FILE}`, function(out, code) {
				let sum = match(out, /^([0-9a-f]{64}) /);
				return { size: st.size, sha256: sum ? sum[1] : null, valid: code == 0,
				         output: trim(replace(out, /^[0-9a-f]{64} [^\n]*\n?/, '')) };
			});
		}
	},

	fw_clear: {
		call: function() { unlink(FW_FILE); return { ok: true }; }
	},


	// Panelin hangi sayfaları göstereceği (GL'deki show_mode benzeri)
	caps: {
		call: function() {
			let b = board();
			let c = uci_();
			let hasWifi = false;
			c.foreach('wireless', 'wifi-device', () => { hasWifi = true; });
			return {
				version: VERSION,
				model: b.model, hostname: b.hostname, release: b.release, ui: ui_get(),
				wifi: hasWifi,
				// ASUS düzeninin durum satırı için (açık erişim noktası SSID'leri)
				ssids: ap_ssids(),
				luci: (access('/usr/share/ucode/luci/uhttpd.uc') || access('/www/cgi-bin/luci')) ? true : false,
				cpufreq: cpufreq() != null,
				leds: length(lsdir('/sys/class/leds') ?? []) > 0,
				pkg: access('/usr/bin/apk') ? 'apk' : (access('/bin/opkg') ? 'opkg' : null),
				rollback: rb_state(),
				sqm: access('/etc/init.d/sqm') ? true : false,
				adblock: access('/etc/init.d/adblock-fast') ? true : false,
				wireguard: (access('/lib/netifd/proto/wireguard.sh') && access('/usr/bin/wg')) ? true : false,
				openvpn: access('/etc/init.d/openvpn') ? true : false,
				ddns: access('/etc/init.d/ddns') ? true : false,
				upnp: access('/etc/init.d/miniupnpd') ? true : false,
				block: access('/sbin/block') ? true : false,
				https: length(glob('/lib/libustream-*.so*') ?? []) > 0,
				upload: access((uci_().get('uhttpd', 'main', 'home') ?? '/www') + '/cgi-bin/cgi-upload') ? true : false
			};
		}
	},

	ping: { call: () => ({ ok: true, time: time() }) },

	// Görünüm ve dil: router'da saklanır, tüm tarayıcılarda aynı
	ui_set: {
		args: { theme: 'x', lang: 'x', layout: 'x', range: 300 },
		call: function(req) {
			let a = req.args, c = uci_();
			if (a.theme != null && index(UI_THEMES, a.theme) < 0) return err('Geçersiz tema');
			if (a.lang != null && index(UI_LANGS, a.lang) < 0) return err('Geçersiz dil');
			if (a.layout != null && index(UI_LAYOUTS, a.layout) < 0) return err('Geçersiz değerler');
			if (a.range != null && index(UI_RANGES, int(a.range)) < 0) return err('Geçersiz değerler');
			c.load('hx21');
			if (c.get('hx21', 'ui') == null) c.set('hx21', 'ui', 'ui');
			if (a.theme != null) c.set('hx21', 'ui', 'theme', a.theme);
			if (a.lang != null) c.set('hx21', 'ui', 'lang', a.lang);
			if (a.layout != null) c.set('hx21', 'ui', 'layout', a.layout);
			if (a.range != null) c.set('hx21', 'ui', 'range', '' + int(a.range));
			c.commit('hx21');
			return ui_get();
		}
	},

	// Giriş ekranı için (oturumsuz): cihaz adı, tema ve dil
	name: {
		call: function() {
			let b = board();
			return { hostname: b.hostname ?? 'OpenWrt', ui: ui_get() };
		}
	},

	// Genel bakış: tek çağrıda her şey (2 sn'de bir sorgulanır)
	status: {
		call: function() {
			let wan = iface_status('wan');
			let wan6 = iface_status('wan6');
			let lan = iface_status('lan');
			let l = split(rd('/proc/loadavg') ?? '0 0 0', ' ');
			let ls = leases(), st = wifi_stations();
			let rs = radios();
			let df = [];
			for (let x in lines(sh('df -k /overlay /tmp'))) {
				let f = split(trim(x), /[ \t]+/);
				if (length(f) >= 6 && f[0] != 'Filesystem')
					push(df, { mount: f[5], total: int(f[1]) * 1024, used: int(f[2]) * 1024 });
			}
			return {
				time: time(),
				board: board(),
				uptime: int(split(rd('/proc/uptime') ?? '0', ' ')[0]),
				load: [ +l[0], +l[1], +l[2] ],
				cpus: cpucount(),
				cpu: cpustat(),
				mem: meminfo(),
				temps: temps(),
				cpufreq: cpufreq(),
				disk: df,
				wan: wan ? { ...wan, ipv6: wan6?.ipv6 ?? wan.ipv6, stats: netstat(wan.device) } : null,
				lan: lan ? { ...lan, stats: netstat(lan.device) } : null,
				clients: { total: length(ls), wifi: length(keys(st)) },
				conntrack: { count: rdint('/proc/sys/net/netfilter/nf_conntrack_count') ?? 0,
				             max: rdint('/proc/sys/net/netfilter/nf_conntrack_max') ?? 0 },
				wifi: map(rs, r => ({ name: r.name, band: r.band, channel: r.channel, up: r.up,
				                      disabled: r.disabled,
				                      ssid: r.ifaces[0]?.ssid ?? '' })),
				rollback: rb_state()
			};
		}
	},

	// Arayüz sayaçları (anlık trafik grafiği)
	traffic: {
		call: function() {
			let out = {};
			for (let d in (lsdir('/sys/class/net') ?? [])) {
				if (d == 'lo') continue;
				out[d] = netstat(d);
			}
			// anlamlı adlar: İnternet, Yerel ağ, Misafir, Wi-Fi bantları (ham cihazlar arayüzde gizli)
			let named = [], seen = {};
			let add = (key, label, dev, sub) => {
				if (!dev || seen[dev] || out[dev] == null) return;
				seen[dev] = true;
				push(named, { key, label, dev, sub });
			};
			let w = iface_status('wan');
			add('wan', 'İnternet', w?.device, 'WAN');
			let l = iface_status('lan');
			add('lan', 'Yerel ağ', l?.device, 'LAN');
			let g = iface_status('guest');
			add('guest', 'Misafir ağı', g?.device, 'misafir');
			let BL = { '2g': '2,4 GHz', '5g': '5 GHz', '6g': '6 GHz', '60g': '60 GHz' };
			for (let r in radios())
				for (let i in r.ifaces)
					if (i.ifname && !i.guest)
						add('wifi-' + i.ifname, 'Wi-Fi ' + (BL[r.band] ?? r.band), i.ifname, i.ssid);
			return { time: time(), devices: out, named };
		}
	},

	// Fiziksel portlar + köprüler
	ports: {
		call: function() {
			let devs = ucall('network.device', 'status') ?? {};
			let c = uci_();
			let used = {};
			c.foreach('network', 'interface', s => {
				let d = s.device;
				if (d) { used[d] ??= []; push(used[d], s['.name']); }
			});
			let br = {};
			c.foreach('network', 'device', s => {
				if (s.type == 'bridge')
					for (let p in (s.ports ?? [])) br[p] = s.name;
			});
			let out = [];
			let conduits = {};
			for (let n in devs) if (devs[n].conduit) conduits[devs[n].conduit] = true;
			for (let name in devs) {
				let d = devs[name];
				// yalnız fiziksel Ethernet/DSA portları; DSA ana arabirimi (conduit),
				// köprü, VLAN, Wi-Fi, ifb (SQM), ppp vb. gösterilmez
				if (d.type == 'bridge' || conduits[name] || index(name, '.') >= 0 ||
				    (d.devtype && index(['ethernet', 'dsa'], d.devtype) < 0) ||
				    match(name, /^(lo|ifb|veth|phy|wlan|teql|gre|ip6|sit|tun|wg|pppoe|br-)/))
					continue;
				let sp = rdint(`/sys/class/net/${name}/speed`);
				push(out, {
					name, up: d.up ?? false, carrier: d.carrier ?? false,
					speed: d.speed ?? (sp && sp > 0 ? sp + 'F' : null),
					mac: d.macaddr, bridge: br[name] ?? null,
					networks: used[name] ?? (br[name] ? used[br[name]] : null) ?? [],
					stats: { rx: d.statistics?.rx_bytes ?? 0, tx: d.statistics?.tx_bytes ?? 0 }
				});
			}
			return { ports: sort(out, (a, b) => (a.name < b.name) ? -1 : 1) };
		}
	},

	// ─────────── cihazlar ───────────
	clients: {
		call: function() {
			let all = {};
			let wdev = iface_status('wan')?.device;
			let ls = leases(), st = wifi_stations();
			let ar = filter(arp(), a => a.dev != wdev);
			let hosts = static_hosts(), blk = blocked_macs();
			for (let l in ls) all[l.mac] = { mac: l.mac, ip: l.ip, name: l.name, lease: l.expires };
			for (let a in ar) {
				if (!all[a.mac]) all[a.mac] = { mac: a.mac, ip: a.ip };
				all[a.mac].online = true;
				all[a.mac].ip ??= a.ip;
			}
			for (let mac in st) {
				all[mac] ??= { mac };
				all[mac].wifi = st[mac];
				all[mac].online = true;
			}
			for (let h in hosts) {
				if (!h.mac) continue;
				all[h.mac] ??= { mac: h.mac, ip: h.ip };
				if (h.ip) all[h.mac].static = h.section;
				all[h.mac].host = h.section;
				if (h.name) all[h.mac].name = h.name;
			}
			for (let mac in blk) {
				all[mac] ??= { mac };
				all[mac].blocked = true;
			}
			// IPv6 komşu tablosundan küresel adresler (ipucunda gösterilir)
			for (let l in lines(sh('ip -6 neigh show 2>/dev/null'))) {
				let m = match(l, /^([0-9a-fA-F:]+) dev [^ ]+ lladdr ([0-9a-f:]+)/);
				if (!m || substr(m[1], 0, 4) == 'fe80') continue;
				let mac = lc(m[2]);
				if (!all[mac]) continue;
				all[mac].ipv6 ??= [];
				if (length(all[mac].ipv6) < 4) push(all[mac].ipv6, m[1]);
			}
			return { time: time(), clients: values(all) };
		}
	},

	client_block: {
		args: { mac: 'mac', block: true },
		call: function(req) {
			let mac = lc(req.args.mac ?? '');
			if (!is_mac(mac)) return err('Geçersiz MAC adresi');
			let c = uci_();
			let sec = 'hx21_block_' + replace(mac, ':', '');
			if (bool(req.args.block)) {
				c.set('firewall', sec, 'rule');
				c.set('firewall', sec, 'name', 'hx21-block-' + mac);
				c.set('firewall', sec, 'src', 'lan');
				c.set('firewall', sec, 'dest', 'wan');
				c.set('firewall', sec, 'src_mac', [mac]);
				c.set('firewall', sec, 'target', 'REJECT');
			} else {
				c.delete('firewall', sec);
			}
			c.commit('firewall');
			bg(RELOAD.firewall);
			return { ok: true };
		}
	},

	// ─────────── statik IP (DHCP rezervasyon) ───────────
	statics: {
		call: () => ({ hosts: static_hosts() })
	},

	static_set: {
		args: { section: 'section', name: 'name', mac: 'mac', ip: 'ip' },
		call: function(req) {
			let a = req.args;
			let mac = lc(a.mac ?? '');
			if (!is_mac(mac)) return err('Geçersiz MAC adresi');
			if (!is_ip4(a.ip)) return err('Geçersiz IP adresi');
			if (a.name && !match(a.name, RE_HOSTNAME)) return err('Ad yalnızca harf, rakam ve - içerebilir');
			let c = uci_();
			let dup = null;
			c.foreach('dhcp', 'host', s => {
				if (s['.name'] != a.section && s.ip == a.ip) dup = s.name ?? s.mac;
			});
			if (dup) return err(`Bu IP zaten ${dup} için ayrılmış`);
			let sec = a.section;
			if (sec && !c.get('dhcp', sec)) return err('Kayıt bulunamadı');
			// aynı MAC için (yalnız adı olan) kayıt varsa onu kullan; ikinci kayıt açma
			if (!sec) for (let h in static_hosts()) if (h.mac == mac) { sec = h.section; break; }
			if (!sec) { c.load('dhcp'); sec = c.add('dhcp', 'host'); }
			c.set('dhcp', sec, 'mac', mac);
			c.set('dhcp', sec, 'ip', a.ip);
			if (a.name) c.set('dhcp', sec, 'name', a.name); else c.delete('dhcp', sec, 'name');
			c.commit('dhcp');
			bg(RELOAD.dhcp);
			return { ok: true, section: sec };
		}
	},

	// Cihazı yeniden adlandır: dhcp host kaydına ad (LuCI gibi; IP sabitlenmez). Boş ad = adı kaldır
	client_name: {
		args: { mac: 'mac', name: 'name' },
		call: function(req) {
			let mac = lc(req.args.mac ?? ''), name = trim(req.args.name ?? '');
			if (!is_mac(mac)) return err('Geçersiz MAC adresi');
			if (name != '' && !match(name, RE_HOSTNAME)) return err('Ad yalnızca harf, rakam ve - içerebilir');
			let c = uci_();
			c.load('dhcp');
			let sec = null, dup = null;
			c.foreach('dhcp', 'host', s => {
				let m = type(s.mac) == 'array' ? s.mac : [ s.mac ];
				if (index(map(m, x => lc(x ?? '')), mac) >= 0) sec = s['.name'];
				else if (name != '' && lc(s.name ?? '') == lc(name)) dup = s.name;
			});
			if (dup) return err(`Bu ad zaten başka bir cihazda: ${dup}`);
			if (name == '') {
				if (!sec) return { ok: true };
				if (c.get('dhcp', sec, 'ip')) c.delete('dhcp', sec, 'name');
				else c.delete('dhcp', sec);          // yalnız ad için açılmış kayıt
			} else {
				if (!sec) { sec = c.add('dhcp', 'host'); c.set('dhcp', sec, 'mac', mac); }
				c.set('dhcp', sec, 'name', name);
			}
			c.commit('dhcp');
			bg(RELOAD.dhcp);
			return { ok: true, section: sec };
		}
	},

	// MAC üretici sorgusu (aruljohn.com). Sonuçlar /tmp'de önbelleğe alınır.
	mac_lookup: {
		args: { mac: 'mac' },
		call: function(req) {
			let mac = lc(req.args.mac ?? '');
			if (!is_mac(mac)) return err('Geçersiz MAC adresi');
			let first = hex(substr(mac, 0, 2));
			if (first & 2) return { mac, random: true, rows: [] };  // yerel/rastgele adres: üreticisi yok
			let key = uc(replace(mac, /:/g, ''));
			let cf = '/tmp/hx21-oui.json';
			let cache = json(rd(cf) ?? '{}') ?? {};
			if (cache[substr(key, 0, 6)]) return { mac, cached: true, rows: cache[substr(key, 0, 6)] };
			let url = `https://aruljohn.com/mac/${key}`;
			let cmd = `uclient-fetch -q -T 12 -O- ${q(url)} 2>/dev/null || curl -fsS -m 12 ${q(url)} 2>/dev/null || wget -q -T 12 -O- ${q(url)} 2>/dev/null`;
			return sh_async(req, cmd, function(html) {
				if (!html || index(html, '<') < 0) return err('MAC sorgu sitesine ulaşılamadı (internet bağlantısını kontrol edin)');
				// sonuç tablosu: <table class="content-table"> … <tr><td>Anahtar</td><td>Değer</td></tr>
				let rows = [];
				let i = index(html, '<table class="content-table">');
				if (i >= 0) {
					let t = substr(html, i);
					let j = index(t, '</table>');
					if (j > 0) t = substr(t, 0, j);
					for (let r in split(t, '<tr>')) {
						let m = match(r, /^<td>([^<]*)<\/td><td>(.*)<\/td><\/tr>/);
						if (!m) continue;
						let v = replace(m[2], /<br *\/?>/g, ', ');
						v = replace(v, /<[^>]+>/g, '');
						v = replace(replace(replace(v, /&amp;/g, '&'), /&nbsp;/g, ' '), /[ \t\n]+/g, ' ');
						push(rows, { k: trim(m[1]), v: trim(v) });
					}
				}
				if (length(rows)) {
					cache[substr(key, 0, 6)] = rows;
					writefile(cf, sprintf('%J', cache));
				}
				return { mac, rows };
			});
		}
	},

	static_del: {
		args: { section: 'section' },
		call: function(req) {
			let c = uci_();
			let s = req.args.section;
			if (type(s) != 'string' || c.get('dhcp', s) != 'host') return err('Kayıt bulunamadı');
			c.delete('dhcp', s);
			c.commit('dhcp');
			bg(RELOAD.dhcp);
			return { ok: true };
		}
	},

	// ─────────── kablosuz ───────────
	wifi_get: {
		call: function(req) {
			let r = radios();
			// Çalışma anındaki gerçek kanal/güç: her radyonun ilk açık arabirimi
			let calls = [], owner = [];
			for (let x in r) {
				for (let i in x.ifaces) {
					if (i.ifname) { push(calls, ['info', { device: i.ifname }]); push(owner, x); break; }
				}
			}
			if (!length(calls) || index(ub().list() ?? [], 'iwinfo') < 0)
				return { radios: r };
			return iwinfo_async(req, calls, function(res) {
				for (let k = 0; k < length(owner); k++) {
					let info = res[k];
					if (info) owner[k].live = { channel: info.channel, txpower: info.txpower, htmode: info.htmode, frequency: info.frequency };
				}
				return { radios: r };
			});
		}
	},

	wifi_set: {
		args: { radio: 'radio', disabled: false, channel: 'auto', htmode: 'x', txpower: 'x',
		        country: 'x', ssid: 'x', key: 'x', encryption: 'x', hidden: false, iface: 'x' },
		call: function(req) {
			let a = req.args;
			let c = uci_();
			if (type(a.radio) != 'string' || c.get('wireless', a.radio) != 'wifi-device')
				return err('Radyo bulunamadı');

			if (a.channel != null) {
				let ch = '' + a.channel;
				if (ch != 'auto' && !(match(ch, /^[0-9]{1,3}$/) && int(ch) >= 1 && int(ch) <= 233))
					return err('Geçersiz kanal');
				c.set('wireless', a.radio, 'channel', ch);
			}
			if (a.htmode != null && a.htmode != '') {
				if (index(HTMODES, a.htmode) < 0) return err('Geçersiz kanal genişliği');
				c.set('wireless', a.radio, 'htmode', a.htmode);
			}
			if (a.txpower != null) {
				let t = '' + a.txpower;
				if (t == '' || t == 'auto') c.delete('wireless', a.radio, 'txpower');
				else if (match(t, /^[0-9]{1,2}$/) && int(t) >= 1 && int(t) <= 30) c.set('wireless', a.radio, 'txpower', t);
				else return err('Verici gücü 1–30 dBm olmalı');
			}
			if (a.country === '') c.delete('wireless', a.radio, 'country');
			else if (a.country != null) {
				if (!match(a.country, /^[A-Z]{2}$/)) return err('Geçersiz ülke kodu');
				c.set('wireless', a.radio, 'country', a.country);
			}
			if (a.disabled != null) {
				if (bool(a.disabled)) c.set('wireless', a.radio, 'disabled', '1');
				else c.delete('wireless', a.radio, 'disabled');
			}

			// Ana erişim noktası (misafir olmayan ilk AP)
			let iface = a.iface;
			if (!iface) {
				c.foreach('wireless', 'wifi-iface', s => {
					if (!iface && s.device == a.radio && (s.mode ?? 'ap') == 'ap' && substr(s['.name'], 0, 10) != 'hx21_guest')
						iface = s['.name'];
				});
			}
			if (a.ssid != null || a.encryption != null || a.key != null || a.hidden != null) {
				if (!iface || c.get('wireless', iface) != 'wifi-iface') return err('Kablosuz ağ bulunamadı');
				if (a.ssid != null) {
					if (!ssid_ok(a.ssid)) return err('Ağ adı 1–32 karakter olmalı');
					c.set('wireless', iface, 'ssid', a.ssid);
				}
				let enc = a.encryption ?? c.get('wireless', iface, 'encryption') ?? 'none';
				if (index(ENCRYPTIONS, enc) < 0) return err('Geçersiz şifreleme türü');
				c.set('wireless', iface, 'encryption', enc);
				if (enc == 'none') c.delete('wireless', iface, 'key');
				else {
					let k = a.key ?? c.get('wireless', iface, 'key');
					if (!psk_ok(k)) return err('Şifre 8–63 karakter olmalı');
					c.set('wireless', iface, 'key', k);
				}
				if (a.hidden != null) {
					if (bool(a.hidden)) c.set('wireless', iface, 'hidden', '1');
					else c.delete('wireless', iface, 'hidden');
				}
			}
			c.commit('wireless');
			bg(RELOAD.wireless);
			return { ok: true };
		}
	},

	wifi_scan: {
		args: { radio: 'radio' },
		call: function(req) {
			let r = null;
			for (let x in radios())
				if (x.name == req.args.radio) r = x;
			if (!r) return err('Radyo bulunamadı');
			let dev = null;
			for (let i in r.ifaces) if (i.ifname) dev = i.ifname;
			if (!dev) return err('Radyo kapalı; tarama için açık olmalı');
			if (index(ub().list() ?? [], 'iwinfo') < 0) return err('Tarama için rpcd-mod-iwinfo paketi gerekli');
			return iwinfo_async(req, [['scan', { device: dev }]], function(res) {
				if (!res[0]) return err('Tarama başarısız (radyo meşgul olabilir, tekrar deneyin)');
				return { results: map(res[0].results ?? [], x => ({ ssid: x.ssid, bssid: x.bssid, channel: x.channel,
				                                                     signal: x.signal, quality: x.quality,
				                                                     enc: enc_desc(x.encryption) })) };
			});
		}
	},

	// ─────────── misafir ağı ───────────
	guest_get: {
		call: function() {
			let c = uci_();
			let r = { exists: c.get('network', 'guest') != null, enabled: false, ssid: 'Misafir',
			          encryption: 'psk2', key: '', radios: [], isolate: true,
			          ipaddr: c.get('network', 'guest', 'ipaddr') ?? null };
			c.foreach('wireless', 'wifi-iface', s => {
				if (substr(s['.name'], 0, 10) != 'hx21_guest') return;
				r.ssid = s.ssid ?? r.ssid;
				r.encryption = s.encryption ?? 'none';
				r.key = s.key ?? '';
				r.isolate = bool(s.isolate);
				if (!bool(s.disabled)) { r.enabled = true; push(r.radios, s.device); }
			});
			return r;
		}
	},

	guest_set: {
		args: { enabled: false, ssid: 'x', key: 'x', encryption: 'x', radios: [], isolate: true },
		call: function(req) {
			let a = req.args;
			let c = uci_();
			let en = bool(a.enabled);
			let rlist = a.radios ?? [];
			if (en) {
				if (!ssid_ok(a.ssid)) return err('Ağ adı 1–32 karakter olmalı');
				let enc = a.encryption ?? 'psk2';
				if (index(ENCRYPTIONS, enc) < 0) return err('Geçersiz şifreleme türü');
				if (enc != 'none' && !psk_ok(a.key)) return err('Şifre 8–63 karakter olmalı');
				if (type(rlist) != 'array' || !length(rlist)) return err('En az bir bant seçin');
				for (let r in rlist)
					if (c.get('wireless', r) != 'wifi-device') return err('Radyo bulunamadı: ' + r);
				guest_ensure(c);
				c.foreach('wireless', 'wifi-device', d => {
					let sec = 'hx21_guest_' + d['.name'];
					let on = index(rlist, d['.name']) >= 0;
					if (!on && !c.get('wireless', sec)) return;
					c.set('wireless', sec, 'wifi-iface');
					c.set('wireless', sec, 'device', d['.name']);
					c.set('wireless', sec, 'mode', 'ap');
					c.set('wireless', sec, 'network', 'guest');
					c.set('wireless', sec, 'ssid', a.ssid);
					c.set('wireless', sec, 'encryption', enc);
					if (enc != 'none') c.set('wireless', sec, 'key', a.key); else c.delete('wireless', sec, 'key');
					c.set('wireless', sec, 'isolate', bool(a.isolate ?? true) ? '1' : '0');
					c.set('wireless', sec, 'disabled', on ? '0' : '1');
				});
				for (let cfg in ['network', 'dhcp', 'firewall', 'wireless']) c.commit(cfg);
				bg(reload_cmd(['network', 'firewall', 'dhcp', 'wireless']));
			} else {
				c.foreach('wireless', 'wifi-iface', s => {
					if (substr(s['.name'], 0, 10) == 'hx21_guest') c.set('wireless', s['.name'], 'disabled', '1');
				});
				c.commit('wireless');
				bg(RELOAD.wireless);
			}
			return { ok: true };
		}
	},

	// ─────────── yerel ağ ───────────
	lan_get: {
		call: function() {
			let c = uci_();
			let ip = c.get('network', 'lan', 'ipaddr') ?? '';
			let mask = c.get('network', 'lan', 'netmask') ?? '255.255.255.0';
			if (type(ip) == 'array') ip = ip[0];
			let cidr = match(ip, /^(.*)\/([0-9]+)$/);
			if (cidr) {
				ip = cidr[1];
				let bits = int(cidr[2]), n = 0;
				for (let i = 0; i < 32; i++) n = n * 2 + (i < bits ? 1 : 0);
				mask = sprintf('%d.%d.%d.%d', (n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255);
			}
			return {
				ipaddr: ip, netmask: mask,
				dhcp: !bool(c.get('dhcp', 'lan', 'ignore')),
				start: int(c.get('dhcp', 'lan', 'start') ?? 100),
				limit: int(c.get('dhcp', 'lan', 'limit') ?? 150),
				leasetime: c.get('dhcp', 'lan', 'leasetime') ?? '12h',
				status: iface_status('lan'),
				rollback: rb_state()
			};
		}
	},

	lan_set: {
		args: { ipaddr: 'x', netmask: 'x', dhcp: true, start: 100, limit: 150, leasetime: '12h' },
		call: function(req) {
			let a = req.args;
			if (!is_ip4(a.ipaddr)) return err('Geçersiz IP adresi');
			if (!mask_ok(a.netmask)) return err('Geçersiz alt ağ maskesi');
			let start = int(a.start ?? 100), limit = int(a.limit ?? 150);
			if (start < 1 || start > 254) return err('Başlangıç 1–254 arası olmalı');
			if (limit < 1 || limit > 65000) return err('Adres sayısı geçersiz');
			let lt = '' + (a.leasetime ?? '12h');
			if (!match(lt, /^([0-9]+[mhd]?|infinite)$/)) return err('Kira süresi örn. 12h, 30m, 1d');
			let host = ip2n(a.ipaddr) & (0xffffffff - ip2n(a.netmask));
			if (host == 0 || host == (0xffffffff - ip2n(a.netmask))) return err('IP, ağ ya da yayın adresi olamaz');

			let c = uci_();
			let guestIp = c.get('network', 'guest', 'ipaddr');
			if (guestIp && (ip2n(guestIp) & ip2n(a.netmask)) == (ip2n(a.ipaddr) & ip2n(a.netmask)))
				return err('Bu ağ misafir ağıyla çakışıyor');

			let oldIp = c.get('network', 'lan', 'ipaddr');
			if (type(oldIp) == 'array') oldIp = oldIp[0];
			rb_snapshot(['network', 'dhcp']);
			c.set('network', 'lan', 'ipaddr', a.ipaddr);
			c.set('network', 'lan', 'netmask', a.netmask);
			if (c.get('dhcp', 'lan') == null) { c.set('dhcp', 'lan', 'dhcp'); c.set('dhcp', 'lan', 'interface', 'lan'); }
			if (bool(a.dhcp ?? true)) c.delete('dhcp', 'lan', 'ignore'); else c.set('dhcp', 'lan', 'ignore', '1');
			c.set('dhcp', 'lan', 'start', '' + start);
			c.set('dhcp', 'lan', 'limit', '' + limit);
			c.set('dhcp', 'lan', 'leasetime', lt);
			c.commit('network');
			c.commit('dhcp');
			let r = rb_arm(['network', 'dhcp']);
			r.ok = true;
			r.new_ip = (split(oldIp ?? '', '/')[0] != a.ipaddr) ? a.ipaddr : null;
			return r;
		}
	},

	// ─────────── internet (WAN) ───────────
	// WAN: bağlantı türü + LuCI'deki genel/gelişmiş seçenekler, VLAN (802.1q), MAC değiştirme,
	// DSL modem (annex/ton/kodlama/hat kipi/SNR/firmware) ve ATM köprüleri (ADSL VPI/VCI).
	wan_get: {
		call: function() {
			let c = uci_();
			let w = c.get_all('network', 'wan') ?? {};
			let dns = w.dns ?? [];
			if (type(dns) == 'string') dns = split(dns, ' ');
			let d = wan_dev(c);
			let ka = split(w.keepalive ?? '', /[ \t,]+/);
			let modem = dsl_modem();
			let dsl = null;
			if (modem) {
				let s = c.get_all('network', 'dsl') ?? {};
				let br = [];
				c.foreach('network', 'atm-bridge', b => push(br, { vpi: b.vpi ?? '', vci: b.vci ?? '', encaps: b.encaps ?? 'llc',
					payload: b.payload ?? 'bridged', atmdev: b.atmdev ?? '', unit: b.unit ?? '' }));
				dsl = { type: modem.type ?? 'adsl', annex: s.annex ?? '', tone: s.tone ?? '', xfer_mode: s.xfer_mode ?? '',
					line_mode: s.line_mode ?? '', ds_snr_offset: s.ds_snr_offset ?? '0', firmware: s.firmware ?? '',
					bridges: br, status: ucall('dsl', 'metrics') ?? null };
			}
			return {
				exists: w['.type'] == 'interface',
				proto: w.proto ?? 'dhcp', ipaddr: w.ipaddr ?? '', netmask: w.netmask ?? '255.255.255.0',
				gateway: w.gateway ?? '', username: w.username ?? '', password: w.password ?? '',
				dns, peerdns: (w.peerdns == null) ? true : bool(w.peerdns),
				mtu: w.mtu ?? '', device: w.device ?? '',
				auto: (w.auto == null) ? true : bool(w.auto), defaultroute: (w.defaultroute == null) ? true : bool(w.defaultroute),
				metric: w.metric ?? '',
				hostname: w.hostname ?? '', broadcast: bool(w.broadcast ?? '0'), clientid: w.clientid ?? '', vendorid: w.vendorid ?? '',
				ac: w.ac ?? '', ac_mac: w.ac_mac ?? '', service: w.service ?? '', host_uniq: w.host_uniq ?? '',
				ppp_ipv6: w.ppp_ipv6 ?? 'auto', reqprefix: w.reqprefix ?? '', norelease: (w.norelease == null) ? true : bool(w.norelease),
				ka_fail: (length(ka) == 2) ? ka[0] : '', ka_int: (length(ka) == 2) ? ka[1] : '', demand: w.demand ?? '',
				vpi: w.vpi ?? '8', vci: w.vci ?? '35', atmdev: w.atmdev ?? '0', encaps: w.encaps ?? 'vc', pppoa: pppoa_ok(),
				base: d.base, vid: d.vlan ? '' + d.vlan.vid : '', qos: d.vlan?.qos ?? [], macaddr: d.macaddr, hwmac: d.hwmac,
				clients: map(filter(leases(), l => l.mac), l => ({ name: l.name, mac: l.mac, ip: l.ip })),
				dsl,
				status: iface_status('wan'), status6: iface_status('wan6'),
				rollback: rb_state()
			};
		}
	},

	wan_set: {
		args: { proto: 'x', ipaddr: 'x', netmask: 'x', gateway: 'x', username: 'x', password: 'x',
		        dns: [], peerdns: true, mtu: 'x', auto: true, defaultroute: true, metric: 'x',
		        hostname: 'x', broadcast: true, clientid: 'x', vendorid: 'x',
		        ac: 'x', ac_mac: 'x', service: 'x', host_uniq: 'x', ppp_ipv6: 'x', reqprefix: 'x', norelease: true,
		        ka_fail: 'x', ka_int: 'x', demand: 'x', vpi: 'x', vci: 'x', atmdev: 'x', encaps: 'x',
		        vid: 'x', qos: [], macaddr: 'x', dsl: {} },
		call: function(req) {
			let a = req.args;
			let c = uci_();
			if (c.get('network', 'wan') != 'interface') return err('WAN arabirimi yok');
			let proto = a.proto;
			if (index(['dhcp', 'static', 'pppoe', 'pppoa'], proto) < 0) return err('Bağlantı türü desteklenmiyor');
			const ppp = (proto == 'pppoe' || proto == 'pppoa');
			if (proto == 'pppoa' && !pppoa_ok()) return err('PPPoA için ppp-mod-pppoa paketi gerekli (Sistem → Paketler)');
			let dns = filter(a.dns ?? [], x => x != '');
			for (let d in dns) if (!is_ip4(d) && !match(d, /^[0-9a-fA-F:]+$/)) return err('Geçersiz DNS: ' + d);
			if (!num_ok(a.mtu, 576, 9200)) return err('MTU 576–9200 arası olmalı');
			if (!num_ok(a.metric, 0, 9999)) return err('Ağ geçidi metriği 0–9999 arası olmalı');
			if (proto == 'static') {
				if (!is_ip4(a.ipaddr)) return err('Geçersiz IP adresi');
				if (!mask_ok(a.netmask)) return err('Geçersiz alt ağ maskesi');
				if (!is_ip4(a.gateway)) return err('Geçersiz ağ geçidi');
				if (!length(dns)) return err('Statik bağlantıda en az bir DNS girin');
			}
			if (proto == 'dhcp') {
				let hn = a.hostname ?? '';
				if (!str_ok(hn, 63) || (hn != '' && hn != '*' && !match(hn, /^[A-Za-z0-9][A-Za-z0-9.-]{0,62}$/))) return err('Geçersiz gönderilecek ad');
				if (!hex_ok(a.clientid)) return err('İstemci kimliği onaltılık (hex) olmalı');
				if (!str_ok(a.vendorid, 64)) return err('Geçersiz üretici sınıfı (vendor ID)');
			}
			if (ppp) {
				if (type(a.username) != 'string' || !length(a.username) || length(a.username) > 128) return err('PPP kullanıcı adı gerekli');
				if (type(a.password) != 'string' || !length(a.password) || length(a.password) > 128) return err('PPP şifresi gerekli');
				if (index(a.username, '\n') >= 0 || index(a.password, '\n') >= 0) return err('Geçersiz karakter');
				if (index(['auto', '0', '1'], a.ppp_ipv6 ?? 'auto') < 0) return err('Geçersiz IPv6 seçimi');
				if (a.reqprefix && a.reqprefix != 'auto' && a.reqprefix != 'no' && !match(a.reqprefix, /^[0-9]{1,3}$/) && !match(a.reqprefix, /^[0-9A-Fa-f:]+\/[0-9]{1,3}$/))
					return err('Geçersiz IPv6 önek isteği');
				if (!num_ok(a.ka_fail, 0, 1000) || !num_ok(a.ka_int, 1, 3600)) return err('LCP yankı değerleri geçersiz');
				if ((a.ka_fail ?? '') == '' && (a.ka_int ?? '') != '') return err('LCP yankı aralığı için hata eşiğini de girin');
				if (!num_ok(a.demand, 0, 86400)) return err('Boşta kalma süresi 0–86400 sn olmalı');
			}
			if (proto == 'pppoe') {
				if (!str_ok(a.ac, 64)) return err('Geçersiz erişim yoğunlaştırıcı (AC) adı');
				if (a.ac_mac && !is_mac(a.ac_mac)) return err('Geçersiz AC MAC adresi');
				if (!str_ok(a.service, 64)) return err('Geçersiz servis adı');
				if (!hex_ok(a.host_uniq)) return err('Host-Uniq onaltılık (hex) olmalı');
			}
			if (proto == 'pppoa') {
				if ((a.vpi ?? '') == '' || !num_ok(a.vpi, 0, 255)) return err('VPI 0–255 arası olmalı');
				if ((a.vci ?? '') == '' || !num_ok(a.vci, 0, 65535)) return err('VCI 0–65535 arası olmalı');
				if (!num_ok(a.atmdev, 0, 9)) return err('ATM cihaz numarası 0–9 olmalı');
				if (index(['vc', 'llc'], a.encaps ?? 'vc') < 0) return err('Geçersiz PPPoA kapsülleme');
			}
			let vid = a.vid ?? '';
			if (!num_ok(vid, 1, 4094)) return err('VLAN kimliği 1–4094 arası olmalı');
			let qos = filter(a.qos ?? [], x => x != '');
			for (let x in qos) if (!match(x, /^[0-7]:[0-7]$/)) return err('QoS eşlemesi "öncelik:PCP" biçiminde olmalı (ör. 0:1)');
			let mac = lc(a.macaddr ?? '');
			if (mac != '' && (!is_mac(mac) || (hex(substr(mac, 0, 2)) & 1))) return err('Geçersiz MAC adresi (tek yayın adresi olmalı)');

			// DSL (yalnız modem varsa)
			let modem = dsl_modem(), ds = a.dsl ?? {};
			if (modem && length(keys(ds))) {
				const vd = (modem.type == 'vdsl');
				if (index(DSL_ANNEX, ds.annex ?? '') < 0) return err('Geçersiz annex');
				if (index(['', 'a', 'av', 'b', 'bv'], ds.tone ?? '') < 0 || (!vd && ds.tone)) return err('Geçersiz ton');
				if (index(['', 'atm', 'ptm'], ds.xfer_mode ?? '') < 0) return err('Geçersiz kodlama kipi');
				if (index(['', 'adsl', 'vdsl'], ds.line_mode ?? '') < 0 || (!vd && ds.line_mode)) return err('Geçersiz hat kipi');
				let so = '' + (ds.ds_snr_offset ?? '0');
				if (!match(so, /^-?[0-9]{1,3}$/) || int(so) < -100 || int(so) > 100 || int(so) % 5) return err('Geçersiz SNR ofseti');
				if (ds.firmware && !match(ds.firmware, RE_PATH)) return err('Geçersiz firmware dosya yolu');
				let units = {};
				for (let b in (ds.bridges ?? [])) {
					if (!num_ok(b.vpi, 0, 255) || b.vpi == '') return err('VPI 0–255 arası olmalı');
					if (!num_ok(b.vci, 0, 65535) || b.vci == '') return err('VCI 0–65535 arası olmalı');
					if (index(['llc', 'vc'], b.encaps) < 0 || index(['bridged', 'routed'], b.payload) < 0) return err('Geçersiz ATM kipi');
					if (!num_ok(b.atmdev, 0, 9) || !num_ok(b.unit, 0, 9)) return err('ATM cihaz/köprü numarası 0–9 olmalı');
					let u = '' + (b.unit ?? '0');
					if (units[u]) return err('İki ATM köprüsü aynı köprü numarasını kullanıyor'); units[u] = true;
				}
			}

			rb_snapshot(['network']);
			for (let o in WAN_OPTS) c.delete('network', 'wan', o);
			c.set('network', 'wan', 'proto', proto);
			let s1 = (o, v) => { if (v != null && v != '') c.set('network', 'wan', o, '' + v); };
			if (proto == 'static') { s1('ipaddr', a.ipaddr); s1('netmask', a.netmask); s1('gateway', a.gateway); }
			if (proto == 'dhcp') {
				s1('hostname', a.hostname); if (a.broadcast) s1('broadcast', '1');
				s1('clientid', lc(a.clientid ?? '')); s1('vendorid', a.vendorid);
			}
			if (ppp) {
				s1('username', a.username); s1('password', a.password);
				if ((a.ppp_ipv6 ?? 'auto') != 'auto') s1('ppp_ipv6', a.ppp_ipv6);
				else { s1('reqprefix', a.reqprefix); if (a.norelease === false) s1('norelease', '0'); }
				if ((a.ka_fail ?? '') != '') s1('keepalive', a.ka_fail + ' ' + ((a.ka_int ?? '') != '' ? a.ka_int : '1'));
				s1('demand', a.demand);
			}
			if (proto == 'pppoe') {
				s1('ac', a.ac); s1('ac_mac', lc(a.ac_mac ?? '')); s1('service', a.service); s1('host_uniq', lc(a.host_uniq ?? ''));
			}
			if (proto == 'pppoa') {
				s1('vpi', a.vpi); s1('vci', a.vci); s1('encaps', a.encaps ?? 'vc');
				if ((a.atmdev ?? '') != '' && a.atmdev != '0') s1('atmdev', a.atmdev);
			}
			if (length(dns)) {
				c.set('network', 'wan', 'dns', dns);
				if (proto != 'static') c.set('network', 'wan', 'peerdns', bool(a.peerdns) ? '1' : '0');
			}
			s1('mtu', a.mtu); s1('metric', a.metric);
			if (a.auto === false) s1('auto', '0');
			if (a.defaultroute === false) s1('defaultroute', '0');

			// VLAN + MAC
			let cur = wan_dev(c), base = cur.base, dev = base;
			if (base) {
				if (vid != '') {
					dev = base + '.' + vid;
					let sid = cur.vlan?.sid;
					if (!sid) { sid = dev_sid(c, dev) ?? c.add('network', 'device'); }
					c.set('network', sid, 'type', '8021q'); c.set('network', sid, 'ifname', base);
					c.set('network', sid, 'vid', '' + vid); c.set('network', sid, 'name', dev);
					c.delete('network', sid, 'egress_qos_mapping');
					if (length(qos)) c.set('network', sid, 'egress_qos_mapping', qos);
				} else if (cur.vlan?.sid && !dev_used(c, cur.dev)) c.delete('network', cur.vlan.sid);
				for (let i in ['wan', 'wan6'])
					if (c.get('network', i) == 'interface' && (i == 'wan' || c.get('network', i, 'device') == cur.dev))
						c.set('network', i, 'device', dev);
				// MAC: WAN'ın kullandığı cihazın (VLAN varsa VLAN cihazının) device bölümünde
				if (cur.dev != dev) { let o = dev_sid(c, cur.dev); if (o && c.get('network', o)) c.delete('network', o, 'macaddr'); }
				let ms = dev_sid(c, dev);
				if (mac != '') {
					if (!ms) { ms = c.add('network', 'device'); c.set('network', ms, 'name', dev); }
					c.set('network', ms, 'macaddr', mac);
				} else if (ms) c.delete('network', ms, 'macaddr');
			}

			if (modem && length(keys(ds))) {
				if (c.get('network', 'dsl') != 'dsl') c.set('network', 'dsl', 'dsl');
				for (let o in ['annex', 'tone', 'xfer_mode', 'line_mode', 'ds_snr_offset', 'firmware']) {
					let v = '' + (ds[o] ?? '');
					if (v == '' || (o == 'ds_snr_offset' && v == '0')) c.delete('network', 'dsl', o); else c.set('network', 'dsl', o, v);
				}
				let old = []; c.foreach('network', 'atm-bridge', b => push(old, b['.name']));
				for (let n in old) c.delete('network', n);
				for (let b in (ds.bridges ?? [])) {
					let n = c.add('network', 'atm-bridge');
					c.set('network', n, 'vpi', '' + b.vpi); c.set('network', n, 'vci', '' + b.vci);
					c.set('network', n, 'encaps', b.encaps); c.set('network', n, 'payload', b.payload);
					if ((b.atmdev ?? '') != '') c.set('network', n, 'atmdev', '' + b.atmdev);
					if ((b.unit ?? '') != '') c.set('network', n, 'unit', '' + b.unit);
				}
			}
			c.commit('network');
			let r = rb_arm(['network']);
			r.ok = true;
			return r;
		}
	},

	apply_confirm: {
		call: function() {
			let was = rb_state().pending;
			unlink(RB_DIR + '/armed');
			return { ok: true, confirmed: was };
		}
	},

	apply_revert: {
		call: function() {
			let s = rb_state();
			if (!s.pending) return err('Geri alınacak bekleyen değişiklik yok');
			unlink(RB_DIR + '/armed');
			let cfgs = [];
			for (let f in glob(RB_DIR + '/*')) {
				let n = replace(f, RB_DIR + '/', '');
				if (n != 'watcher' && n != 'armed' && RELOAD[n]) { writefile('/etc/config/' + n, readfile(f)); push(cfgs, n); }
			}
			bg(reload_cmd(cfgs));
			return { ok: true };
		}
	},

	// ─────────── port yönlendirme ───────────
	portfw_list: {
		call: function() {
			let c = uci_();
			let out = [];
			c.foreach('firewall', 'redirect', s => {
				let proto = s.proto ?? 'tcp udp';
				if (type(proto) == 'array') proto = join(' ', proto);
				push(out, { section: s['.name'], name: s.name ?? '', proto, src_dport: s.src_dport ?? '',
				            dest_ip: s.dest_ip ?? '', dest_port: s.dest_port ?? s.src_dport ?? '',
				            enabled: (s.enabled == null) ? true : bool(s.enabled),
				            target: s.target ?? 'DNAT', src: s.src ?? '' });
			});
			return { rules: out };
		}
	},

	portfw_set: {
		args: { section: 'x', name: 'x', proto: 'x', src_dport: 'x', dest_ip: 'x', dest_port: 'x', enabled: true },
		call: function(req) {
			let a = req.args;
			let protos = { 'tcp': ['tcp'], 'udp': ['udp'], 'tcp udp': ['tcp', 'udp'] };
			if (!protos[a.proto]) return err('Protokol tcp, udp ya da ikisi olmalı');
			if (!ports_ok(a.src_dport)) return err('Dış port geçersiz (örn. 8080 veya 1000-2000)');
			let dp = (a.dest_port == null || a.dest_port == '') ? a.src_dport : a.dest_port;
			if (!ports_ok(dp)) return err('İç port geçersiz');
			if (!is_ip4(a.dest_ip)) return err('Hedef IP geçersiz');
			if (a.name && (length(a.name) > 48 || !match(a.name, /^[A-Za-z0-9 _.-]+$/))) return err('Ad yalnızca harf/rakam içerebilir');
			let c = uci_();
			let sec = a.section;
			if (sec && c.get('firewall', sec) != 'redirect') return err('Kural bulunamadı');
			if (!sec) { c.load('firewall'); sec = c.add('firewall', 'redirect'); }
			c.set('firewall', sec, 'name', a.name || `fw-${a.src_dport}`);
			c.set('firewall', sec, 'target', 'DNAT');
			c.set('firewall', sec, 'src', 'wan');
			c.set('firewall', sec, 'dest', 'lan');
			c.set('firewall', sec, 'proto', protos[a.proto]);
			c.set('firewall', sec, 'src_dport', a.src_dport);
			c.set('firewall', sec, 'dest_ip', a.dest_ip);
			c.set('firewall', sec, 'dest_port', dp);
			c.set('firewall', sec, 'enabled', bool(a.enabled ?? true) ? '1' : '0');
			c.commit('firewall');
			bg(RELOAD.firewall);
			return { ok: true, section: sec };
		}
	},

	portfw_del: {
		args: { section: 'x' },
		call: function(req) {
			let c = uci_();
			if (type(req.args.section) != 'string' || c.get('firewall', req.args.section) != 'redirect')
				return err('Kural bulunamadı');
			c.delete('firewall', req.args.section);
			c.commit('firewall');
			bg(RELOAD.firewall);
			return { ok: true };
		}
	},

	// ─────────── sistem ───────────
	system_get: {
		call: function() {
			let c = uci_();
			let sys = null;
			c.foreach('system', 'system', s => { sys ??= s; });
			let ntp = c.get_all('system', 'ntp') ?? {};
			return {
				hostname: sys?.hostname ?? 'OpenWrt', zonename: sys?.zonename ?? 'UTC',
				timezone: sys?.timezone ?? 'UTC',
				ntp: (ntp.enabled == null) ? true : bool(ntp.enabled),
				ntp_servers: ntp.server ?? [],
				time: time(), board: board()
			};
		}
	},

	system_set: {
		args: { hostname: 'x', zonename: 'x', timezone: 'x', ntp: true, ntp_servers: [] },
		call: function(req) {
			let a = req.args;
			if (!match(a.hostname ?? '', RE_HOSTNAME)) return err('Cihaz adı harf, rakam ve - içerebilir');
			if (a.zonename && !match(a.zonename, RE_ZONE)) return err('Geçersiz saat dilimi');
			if (a.timezone && !match(a.timezone, RE_TZ)) return err('Geçersiz saat dilimi');
			let servers = filter(a.ntp_servers ?? [], x => x != '');
			for (let s in servers) if (!is_host(s)) return err('Geçersiz NTP sunucusu: ' + s);
			let c = uci_();
			let sec = null;
			c.foreach('system', 'system', s => { sec ??= s['.name']; });
			if (!sec) return err('system bölümü yok');
			c.set('system', sec, 'hostname', a.hostname);
			if (a.zonename) c.set('system', sec, 'zonename', a.zonename);
			if (a.timezone) c.set('system', sec, 'timezone', a.timezone);
			if (c.get('system', 'ntp') == null) c.set('system', 'ntp', 'timeserver');
			c.set('system', 'ntp', 'enabled', bool(a.ntp ?? true) ? '1' : '0');
			if (length(servers)) c.set('system', 'ntp', 'server', servers);
			c.commit('system');
			bg(RELOAD.system);
			return { ok: true };
		}
	},

	password_set: {
		args: { password: 'x' },
		call: function(req) {
			let p = req.args.password;
			if (type(p) != 'string' || length(p) < 6 || length(p) > 128) return err('Parola en az 6 karakter olmalı');
			if (index(p, '\n') >= 0) return err('Parola satır sonu içeremez');
			// LuCI ile aynı yöntem: busybox passwd (shadow-utils kuruluysa onu atla)
			let pw = access('/bin/busybox') ? '/bin/busybox passwd' : 'passwd';
			let rc = system(`(echo ${q(p)}; sleep 1; echo ${q(p)}) | ${pw} root >/dev/null 2>&1`);
			return rc == 0 ? { ok: true } : err('Parola değiştirilemedi');
		}
	},

	services: {
		call: function() {
			let running = {};
			let sl = ucall('service', 'list') ?? {};
			for (let n in sl) {
				let r = false;
				for (let i in (sl[n].instances ?? {})) if (sl[n].instances[i].running) r = true;
				running[n] = r;
			}
			let out = [];
			for (let n in (lsdir('/etc/init.d') ?? [])) {
				if (!match(n, RE_NAME)) continue;
				let st = stat('/etc/init.d/' + n);
				if (!st || st.type != 'file') continue;
				let en = length(glob(`/etc/rc.d/S??${n}`) ?? []) > 0;
				push(out, { name: n, enabled: en, running: exists(running, n) ? running[n] : null });
			}
			return { services: sort(out, (a, b) => (a.name < b.name) ? -1 : 1) };
		}
	},

	service_action: {
		args: { name: 'x', action: 'x' },
		call: function(req) {
			let n = req.args.name, a = req.args.action;
			if (type(n) != 'string' || !match(n, RE_NAME) || !access('/etc/init.d/' + n)) return err('Servis bulunamadı');
			if (index(SVC_ACTIONS, a) < 0) return err('Geçersiz işlem');
			if (n == 'rpcd' || n == 'uhttpd') {
				if (a == 'stop' || a == 'disable') return err('Panelin çalıştığı servis durdurulamaz');
				bg(`/etc/init.d/${n} ${a}`);
				return { ok: true };
			}
			return sh_async(req, `/etc/init.d/${n} ${a}`, (out, code) => ({ ok: code == 0, code, output: out }));
		}
	},

	logs: {
		args: { lines: 200, source: 'system' },
		call: function(req) {
			let n = int(req.args.lines ?? 200);
			if (n < 10) n = 10;
			if (n > 1000) n = 1000;
			let out = (req.args.source == 'kernel') ? sh(`dmesg | tail -n ${n}`) : sh(`logread -l ${n}`);
			return { lines: lines(out) };
		}
	},

	backup: {
		call: function(req) {
			let f = '/tmp/hx21-backup.tar.gz';
			unlink(f);
			return sh_async(req, `sysupgrade -b ${f}`, function() {
				let d = readfile(f);
				unlink(f);
				if (d == null) return err('Yedek oluşturulamadı');
				let b = board();
				return { name: sprintf('backup-%s-%s.tar.gz', b.hostname ?? 'openwrt', replace(sh("date +%Y%m%d"), '\n', '')),
				         data: b64enc(d) };
			});
		}
	},

	restore: {
		args: { data: 'x' },
		call: function(req) {
			let d = req.args.data;
			if (type(d) != 'string' || length(d) < 16 || length(d) > 4 * 1024 * 1024) return err('Geçersiz yedek dosyası');
			let bin = b64dec(d);
			if (bin == null || substr(bin, 0, 2) != '\x1f\x8b') return err('Dosya bir .tar.gz yedeği değil');
			let f = '/tmp/hx21-restore.tar.gz';
			writefile(f, bin);
			let rc = system(`tar -tzf ${f} >/dev/null 2>&1`);
			if (rc != 0) { unlink(f); return err('Yedek arşivi bozuk'); }
			bg(`sysupgrade -r ${f} && rm -f ${f} && reboot`);
			return { ok: true };
		}
	},

	reboot: {
		call: function() {
			bg('reboot');
			return { ok: true };
		}
	},

	factory_reset: {
		args: { confirm: 'x' },
		call: function(req) {
			if (req.args.confirm != 'SIFIRLA') return err('Onay metni hatalı');
			bg('firstboot -y && reboot');
			return { ok: true };
		}
	},

	// ─────────── enerji ───────────
	power_get: {
		call: function() {
			let c = uci_();
			return {
				cpufreq: cpufreq(),
				saved_governor: c.get('hx21', 'power', 'governor') ?? '',
				leds_off: bool(c.get('hx21', 'power', 'leds_off')),
				leds: leds(),
				schedule: schedule_get(),
				radios: map(radios(), r => ({ name: r.name, band: r.band, txpower: r.txpower, disabled: r.disabled })),
				temps: temps()
			};
		}
	},

	power_set: {
		args: { governor: 'x', leds_off: false, schedule: {} },
		call: function(req) {
			let a = req.args;
			let c = uci_();
			if (c.get('hx21', 'power') == null) {
				if (!access('/etc/config/hx21')) writefile('/etc/config/hx21', '');
				c.set('hx21', 'power', 'power');
			}
			if (a.governor != null && a.governor != '') {
				let cf = cpufreq();
				if (!cf) return err('Bu cihazda CPU frekans ölçekleme yok');
				if (index(cf.governors, a.governor) < 0) return err('Desteklenmeyen governor');
				for (let p in glob('/sys/devices/system/cpu/cpufreq/policy*'))
					writefile(p + '/scaling_governor', a.governor);
				c.set('hx21', 'power', 'governor', a.governor);
			}
			if (a.leds_off != null) {
				c.set('hx21', 'power', 'leds_off', bool(a.leds_off) ? '1' : '0');
				system(bool(a.leds_off) ? '/etc/init.d/hx21 leds_off' : '/etc/init.d/led restart');
			}
			let s = a.schedule;
			if (type(s) == 'object' && s.enabled != null) {
				if (bool(s.enabled)) {
					if (!match(s.off ?? '', RE_TIME) || !match(s.on ?? '', RE_TIME)) return err('Saat SS:DD biçiminde olmalı');
					if (!match(s.days ?? '*', /^(\*|[0-6](,[0-6]){0,6}|[0-6]-[0-6])$/)) return err('Geçersiz gün seçimi');
					schedule_set(true, s.off, s.on, s.days ?? '*');
				} else schedule_set(false);
			}
			c.commit('hx21');
			return { ok: true };
		}
	},

	// ─────────── tanılama ───────────
	diag: {
		args: { tool: 'x', host: 'x' },
		call: function(req) {
			let h = req.args.host;
			if (!is_host(h)) return err('Geçersiz adres');
			let cmds = {
				ping: `ping -c 4 -W 1 ${q(h)}`,
				ping6: `ping -6 -c 4 -W 1 ${q(h)}`,
				traceroute: `traceroute -q 1 -w 1 -m 15 ${q(h)}`,
				nslookup: `nslookup ${q(h)}`
			};
			let cmd = cmds[req.args.tool];
			if (!cmd) return err('Geçersiz araç');
			return sh_async(req, cmd, (out) => ({ output: out }));
		}
	}
};

return { hx21: methods };
