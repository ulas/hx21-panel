// Test ortamı: OpenWrt'de procd/netifd/hostapd/iwinfo'nun sunduğu ubus
// nesnelerinin sahte karşılıkları. hx21 eklentisi GERÇEK rpcd içinde çalışır;
// yalnızca bu sistem nesneleri taklit edilir.
'use strict';
import * as uloop from 'uloop';
import { connect } from 'ubus';
import { cursor } from 'uci';

uloop.init();
const conn = connect();
const t0 = time();
let rx = 123456789, tx = 23456789;

function iface(name, extra) {
	return { call: function() { return { up: true, uptime: time() - t0 + 3600, l3_device: extra.dev, device: extra.dev,
		proto: extra.proto, 'ipv4-address': extra.a4 ? [extra.a4] : [], 'ipv6-address': extra.a6 ? [extra.a6] : [],
		route: extra.gw ? [{ target: '0.0.0.0', mask: 0, nexthop: extra.gw }] : [],
		'dns-server': extra.dns ?? [] }; } };
}

conn.publish('system', {
	board: { call: () => ({ kernel: '6.12.58', hostname: cursor().get('system', '@system[0]', 'hostname') ?? 'HX21',
		system: 'ARMv8 Processor rev 4', model: 'Imou HX21', board_name: 'imou,lc-hx3001',
		release: { distribution: 'OpenWrt', version: '25.12.6', target: 'mediatek/filogic',
		           description: 'OpenWrt 25.12.6 r32561' } }) },
	info: { call: () => ({ uptime: time() - t0 }) }
});

const IFS = {};
IFS.wan = { status: iface('wan', { dev: 'eth0', proto: 'dhcp',
	a4: { address: '192.168.0.105', mask: 24 }, gw: '192.168.0.1', dns: ['192.168.0.1'] }) };
IFS.wan6 = { status: iface('wan6', { dev: 'eth0', proto: 'dhcpv6',
	a6: { address: '2a02:e0:1234::5', mask: 64 } }) };
IFS.lan = { status: iface('lan', { dev: 'lo', proto: 'static',
	a4: { address: '192.168.1.1', mask: 24 } }) };
for (let n in IFS) conn.publish('network.interface.' + n, { ...IFS[n], up: { call: () => ({}) }, down: { call: () => ({}) } });

conn.publish('network.interface', { dump: { call: function() {
	let out = [];
	for (let n in ['lan', 'wan', 'wan6']) {
		let s = IFS[n].status.call();
		if (s) { s.interface = n; push(out, s); }
	}
	return { interface: out };
} } });

conn.publish('network.device', { status: { call: function() {
	rx += 1500000; tx += 300000;
	return {
		'br-lan': { type: 'bridge', up: true, carrier: true, 'bridge-members': ['lan1', 'lan2', 'lan3'] },
		wan:  { type: 'Network device', devtype: 'ethernet', conduit: 'eth0', up: true, carrier: true, speed: '1000F', macaddr: '9c:a0:00:11:22:01', statistics: { rx_bytes: rx, tx_bytes: tx } },
		lan1: { type: 'Network device', devtype: 'ethernet', conduit: 'eth0', up: true, carrier: true, speed: '1000F', macaddr: '9c:a0:00:11:22:00', statistics: { rx_bytes: 9000000, tx_bytes: 52000000 } },
		lan2: { type: 'Network device', devtype: 'ethernet', conduit: 'eth0', up: true, carrier: false, macaddr: '9c:a0:00:11:22:00', statistics: { rx_bytes: 0, tx_bytes: 0 } },
		lan3: { type: 'Network device', devtype: 'ethernet', conduit: 'eth0', up: true, carrier: true, speed: '100F', macaddr: '9c:a0:00:11:22:00', statistics: { rx_bytes: 4500, tx_bytes: 88000 } },
		eth0: { type: 'Network device', devtype: 'ethernet', up: true, carrier: true, speed: '2500F', statistics: { rx_bytes: 1, tx_bytes: 1 } },
		ifb0: { type: 'Network device', devtype: 'ethernet', up: true, carrier: true, statistics: { rx_bytes: 1, tx_bytes: 1 } },
		'phy0-ap0': { type: 'Network device', devtype: 'wlan', up: true, carrier: true },
	};
} } });

conn.publish('network.wireless', { status: { call: function() {
	let c = cursor(), out = {}, idx = {};
	c.foreach('wireless', 'wifi-device', d => {
		out[d['.name']] = { up: d.disabled != '1', pending: false, config: { band: d.band, channel: d.channel }, interfaces: [] };
		idx[d['.name']] = 0;
	});
	c.foreach('wireless', 'wifi-iface', i => {
		let r = out[i.device];
		if (!r) return;
		let n = replace(i.device, 'radio', '');
		push(r.interfaces, { section: i['.name'], ifname: (r.up && i.disabled != '1') ? sprintf('phy%s-ap%d', n, idx[i.device]++) : null, config: { ssid: i.ssid } });
	});
	return out;
} } });

conn.publish('hostapd.phy0-ap0', { get_clients: { call: () => ({ freq: 2412, clients: {
	'c8:3a:35:aa:01:02': { auth: true, assoc: true, authorized: true, signal: -48, rate: { rx: 144400, tx: 172000 }, bytes: { rx: 81234567, tx: 912345678 } },
	'3c:22:fb:12:34:56': { auth: true, assoc: true, authorized: true, signal: -71, rate: { rx: 65000, tx: 72200 }, bytes: { rx: 1234567, tx: 4567890 } }
} }) } });
conn.publish('hostapd.phy1-ap0', { get_clients: { call: () => ({ freq: 5180, clients: {
	'f0:18:98:77:66:55': { auth: true, assoc: true, authorized: true, signal: -55, rate: { rx: 1201000, tx: 960000 }, bytes: { rx: 5512345678, tx: 312345678 } }
} }) } });

conn.publish('service', { list: { call: () => ({
	dnsmasq: { instances: { cfg01: { running: true } } },
	dropbear: { instances: { instance1: { running: true } } },
	uhttpd: { instances: { instance1: { running: true } } },
	rpcd: { instances: { instance1: { running: true } } },
	odhcpd: { instances: { instance1: { running: false } } }
}) } });

// DSL modem durumu (lantiq "dsl metrics" biçimi; yalnız /etc/board.json'da dsl.modem varken panel okur)
conn.publish('dsl', { metrics: { call: () => ({
	api_version: '4.23.1', firmware_version: '5.9.1.4.0.7', chipset: 'Lantiq-VRX200', driver_version: '1.11.1',
	state: 'Showtime with TC-Layer sync', state_num: 7, up: true, uptime: 7342, mode: 'VDSL2 (G.993.2) Profile 17a',
	upstream: { vector: true, data_rate: 9989000, snr: 9.1, attn: 8.8 },
	downstream: { vector: true, data_rate: 49993000, snr: 10.4, attn: 13.6 }
}) } });
uloop.run();
