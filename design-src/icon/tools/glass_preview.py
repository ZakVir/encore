def icon(S, v='default', shadow=True):
    k=S/1024
    P={'default':dict(bg='linear-gradient(160deg,#FF6B8B 0%,#E0245E 55%,#7A1FA2 100%)',back='rgba(255,255,255,0.42)',front='rgba(255,255,255,0.86)',rec=('#FF6A86','#FF375F','#D81B4B'),hole='rgba(255,255,255,0.95)'),
       'dark':dict(bg='linear-gradient(160deg,#3A1230 0%,#1A0B16 60%,#0E0610 100%)',back='rgba(255,55,95,0.55)',front='rgba(242,242,247,0.9)',rec=('#FF6A86','#FF375F','#C2143F'),hole='rgba(242,242,247,0.95)'),
       'tinted':dict(bg='linear-gradient(160deg,#2c2c2e 0%,#111 100%)',back='rgba(255,255,255,0.22)',front='rgba(255,255,255,0.78)',rec=('#b0b0b5','#8e8e93','#5a5a60'),hole='rgba(255,255,255,0.9)'),
       'clear':dict(bg='rgba(255,255,255,0.14)',back='rgba(255,255,255,0.28)',front='rgba(255,255,255,0.5)',rec=('rgba(255,255,255,0.9)','rgba(255,255,255,0.7)','rgba(255,255,255,0.5)'),hole='rgba(255,255,255,0.15)')}[v]
    spec=lambda a=0.95: f'inset 0 {max(1,2.4*k):.1f}px {max(1,2.4*k):.1f}px rgba(255,255,255,{a}), inset 0 -{max(1,1.6*k):.1f}px {max(1,2*k):.1f}px rgba(255,255,255,0.35), inset 0 0 0 {max(0.5,1.2*k):.1f}px rgba(255,255,255,0.4)'
    out=f'0 {18*k:.1f}px {40*k:.1f}px rgba(40,0,30,0.28)' if shadow else 'none'
    blur=f'backdrop-filter:blur({max(1,22*k):.1f}px) saturate(1.7);-webkit-backdrop-filter:blur({max(1,22*k):.1f}px) saturate(1.7);'
    r1,r2,r3=P['rec']
    cx,cy,R,h=598*k,598*k,194*k,38*k
    rec=f'''<svg width="{S}" height="{S}" viewBox="0 0 {S} {S}" style="position:absolute;left:0;top:0;overflow:visible">
 <defs><radialGradient id="rg{v}{S}" cx="0.38" cy="0.3" r="0.85"><stop offset="0" stop-color="{r1}"/><stop offset="0.6" stop-color="{r2}"/><stop offset="1" stop-color="{r3}"/></radialGradient>
 <linearGradient id="sp{v}{S}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity="0.85"/><stop offset="0.45" stop-color="#fff" stop-opacity="0"/></linearGradient>
 <mask id="mk{v}{S}"><rect width="{S}" height="{S}" fill="#fff"/><circle cx="{cx}" cy="{cy}" r="{h}" fill="#000"/></mask>
 <filter id="sh{v}{S}" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="{14*k:.1f}" stdDeviation="{16*k:.1f}" flood-color="{r3}" flood-opacity="0.55"/></filter></defs>
 <g mask="url(#mk{v}{S})"><circle cx="{cx}" cy="{cy}" r="{R}" fill="url(#rg{v}{S})" filter="url(#sh{v}{S})"/>
 <circle cx="{cx}" cy="{cy}" r="{R-1.2*k}" fill="none" stroke="url(#sp{v}{S})" stroke-width="{max(1,5*k):.1f}"/>
 <circle cx="{cx}" cy="{cy}" r="{R*0.62}" fill="none" stroke="rgba(255,255,255,0.18)" stroke-width="{max(0.5,3*k):.1f}"/></g>
 <circle cx="{cx}" cy="{cy}" r="{h}" fill="{P['hole']}"/>
</svg>'''
    sheen=f'<div style="position:absolute;inset:0;border-radius:inherit;box-shadow:inset 0 {max(1,3*k):.1f}px {max(1,3*k):.1f}px rgba(255,255,255,0.5), inset 0 -{max(1,2*k):.1f}px {max(1,3*k):.1f}px rgba(0,0,0,0.18);background:linear-gradient(180deg,rgba(255,255,255,0.16),rgba(255,255,255,0) 40%);pointer-events:none"></div>'
    base=f'{blur}' if v=='clear' else ''
    return f'''<div style="position:relative;width:{S}px;height:{S}px;border-radius:{S*0.2237:.1f}px;overflow:hidden;background:{P['bg']};{base}box-shadow:{f"0 {S/40:.1f}px {S/14:.1f}px rgba(0,0,0,0.28)" if shadow else "none"}">
 <div style="position:absolute;left:{160*k:.1f}px;top:{160*k:.1f}px;width:{492*k:.1f}px;height:{492*k:.1f}px;border-radius:{118*k:.1f}px;background:{P['back']};{blur}box-shadow:{spec(0.9)},{out}"></div>
 <div style="position:absolute;left:{332*k:.1f}px;top:{332*k:.1f}px;width:{532*k:.1f}px;height:{532*k:.1f}px;border-radius:{126*k:.1f}px;background:{P['front']};{blur}box-shadow:{spec(1)},{out}"></div>
 {rec}{sheen}</div>'''
