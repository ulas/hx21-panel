#!/usr/bin/env python3
# GL.iNet firmware tema dosyalarından (/www/theme/base.css + default|classic|dark/index.css) panelin
# --gl-* / --g-* belirteç bloğunu üretir. Kullanım: python3 tools/gl-tokens.py <firmware-rootfs>/www > tokens.css
# (index.css dosyaları firmware içinde .gz; önce gunzip -k).
import re, sys
www=sys.argv[1]
TR={'顶部标题栏标题色':'üst çubuk başlığı','导航标题色，用于页面标题、面包屑导航':'sayfa başlığı / içerik yolu','标题色，用于卡片标题、页签':'kart başlığı, sekme',
'子标题色，用于组标题':'grup başlığı, tablo başlığı','强文本色，用于重要内容':'önemli metin','标准文本色，用于参数值、输入框内容':'değer, giriş kutusu metni',
'弱文本色，用于参数名、图标':'parametre adı, simge','提示文本色，用于输入框提示':'ipucu / yer tutucu','标记文本色':'etiket metni','主背景色，页面最底层背景':'en alt sayfa zemini',
'顶部标题栏背景色':'üst çubuk zemini','页面内容背景色':'içerik zemini','卡片背景色':'kart zemini','标题背景色，用于卡片标题、页签':'kart başlık şeridi','子标题背景色，用于组标题':'grup başlığı zemini',
'展开面板背景色':'açılır panel zemini','控件背景色，用于 switch、toggle 等':'anahtar düğmesi topuzu','禁用背景色':'devre dışı zemin','标记背景色':'etiket zemini','logo':'logo',
'左侧导航栏':'sol menü','可操作 icon':'tıklanabilir simge','状态面板':'durum paneli (cihaz görseli)','状态面板背景':'durum paneli zemini','登录面板背景':'giriş ekranı zemini','滑动条颜色':'kaydırma çubuğu','文字按钮变量值：':'metin düğmesi / bağlantı'}
def parse(p):
    s=open(p).read(); s=re.sub(r'\s+',' ',s)
    return [(m.group(2),m.group(3).strip(),(m.group(1) or '').strip()) for m in re.finditer(r'(?:/\*\s*([^*]*?)\s*\*/\s*)?(--[a-z0-9-]+)\s*:\s*([^;]+);',s)]
out=['/* ═══ GL.iNet gl-sdk4 tema belirteçleri — GL-BE14000 firmware 4.11.0 beta7, /www/theme/{base,default,classic,dark}.css',
     '     dosyalarından birebir aktarıldı (tools/gl-tokens.py). Elle değiştirmeyin: panelin kendi değişkenleri aşağıda bunlara bağlanır. ═══ */',':root {']
for k,v,c in parse(www+'/theme/base.css'): out.append(f'  {k}: {v};')
out.append('}')
for t,sel in (('default',':root, [data-theme="default"]'),('classic','[data-theme="classic"]'),('dark','[data-theme="dark"]')):
    out.append(f'{sel} {{'); line=[]
    for k,v,c in parse(f'{www}/theme/{t}/index.css'):
        k='--g-'+k[2:]
        v=re.sub(r'\s*,\s*',', ',re.sub(r'\(\s+','(',re.sub(r'\s+\)',')',v)))
        if c and t=='default': out.append(f'  /* {TR.get(c,c)} */')
        out.append(f'  {k}: {v};')
    out.append('}')
print('\n'.join(out))
