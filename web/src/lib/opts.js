import { t as $t } from './i18n';
// Ortak seçenek listeleri (backend SCHEMA ile aynı değerler)
export const o = (...a) => a.map((x) => (Array.isArray(x) ? x : [x, x]));
export const BOOLDEF = (key, label, def = false, extra = {}) => ({ key, label, type: 'bool', def, ...extra });

export const PROTO = o(['static', $t('Statik adres')], ['dhcp', $t('DHCP istemcisi')], ['dhcpv6', $t('DHCPv6 istemcisi')], ['pppoe', 'PPPoE'], ['none', $t('Yönetilmeyen')], ['wireguard', 'WireGuard']);
export const FWPOL = o(['ACCEPT', $t('Kabul (ACCEPT)')], ['REJECT', $t('Reddet (REJECT)')], ['DROP', $t('Düşür (DROP)')]);
export const FAMILY = o(['', $t('IPv4 ve IPv6')], ['ipv4', $t('Yalnız IPv4')], ['ipv6', $t('Yalnız IPv6')]);
export const ENC = o(['none', $t('Açık (şifresiz)')], ['psk2', 'WPA2-PSK'], ['psk-mixed', 'WPA/WPA2-PSK'], ['sae', 'WPA3-SAE'], ['sae-mixed', 'WPA2/WPA3'], ['owe', $t('OWE (şifresiz, gizli)')], ['psk', $t('WPA-PSK (eski)')]);
export const HTMODES = o('', 'HT20', 'HT40', 'VHT20', 'VHT40', 'VHT80', 'VHT160', 'HE20', 'HE40', 'HE80', 'HE160', 'EHT20', 'EHT40', 'EHT80', 'EHT160', 'EHT320').map((x) => (x[0] === '' ? ['', $t('Varsayılan')] : x));
export const RA = o(['disabled', $t('Kapalı')], ['server', $t('Sunucu')], ['relay', $t('Aktarma (relay)')], ['hybrid', $t('Karma (hybrid)')]);
