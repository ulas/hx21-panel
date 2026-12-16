// Gerçekteki gibi: iwinfo nesnesi rpcd'nin KENDİ içinde (rpcd-mod-iwinfo) çalışır.
// hx21.uc ile aynı süreçte olduğu için senkron çağrı kilitlenmeye yol açar.
'use strict';
return { iwinfo: {
	info: { args: { device: 'x' }, call: (r) => ({ channel: substr(r.args.device, 3, 1) == '1' ? 36 : 1, txpower: 20, htmode: 'HE80', frequency: 5180 }) },
	scan: { args: { device: 'x' }, call: () => ({ results: [
		{ ssid: 'TurkTelekom_ZX', bssid: '00:11:22:33:44:55', channel: 6, signal: -67, quality: 43, encryption: { enabled: true, wpa: [2], authentication: ['psk'], ciphers: ['ccmp'] } },
		{ ssid: 'Kat_1', bssid: '00:11:22:33:44:56', channel: 1, signal: -52, quality: 58, encryption: { enabled: true, wpa: [2, 3], authentication: ['psk', 'sae'], ciphers: ['ccmp'] } },
		{ ssid: 'Acik-Ag', bssid: '00:11:22:33:44:57', channel: 11, signal: -80, quality: 20, encryption: { enabled: false } }
	] }) }
} };
