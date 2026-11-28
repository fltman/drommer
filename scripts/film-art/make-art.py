#!/usr/bin/env python3
"""The film talk's pictures ("Agents at Work"), designed for it in the series' colours: SVG, rendered to 1920x1080 PNG
with rsvg-convert. Invented data, no people, no brands. Usage: make-art.py <output folder>"""
import os, subprocess, sys

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
NAVY, NAVY2, BLUE, LIGHT, WARM, CORAL, INK = "#0a1230", "#14214f", "#5b8cff", "#a9bdff", "#ffd36b", "#ff8f70", "#e9eeff"
FONT = "Helvetica Neue, Helvetica, Arial, sans-serif"

def defs(extra=""):
    return f"""<defs>
  <radialGradient id="bg" cx="50%" cy="38%" r="80%"><stop offset="0" stop-color="{NAVY2}"/><stop offset="1" stop-color="{NAVY}"/></radialGradient>
  <filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="40"/></filter>
  <filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="8"/></filter>
  <linearGradient id="barg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{LIGHT}"/><stop offset="1" stop-color="{BLUE}"/></linearGradient>
  <linearGradient id="warmg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe7a6"/><stop offset="1" stop-color="{WARM}"/></linearGradient>
  {extra}
</defs>"""

def grid(opacity=0.07):
    lines = "".join(f'<line x1="{x}" y1="0" x2="{x}" y2="1080"/>' for x in range(0, 1921, 80))
    lines += "".join(f'<line x1="0" y1="{y}" x2="1920" y2="{y}"/>' for y in range(0, 1081, 80))
    return f'<g stroke="{LIGHT}" stroke-opacity="{opacity}" stroke-width="1">{lines}</g>'

def svg(body, extra=""):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080">{defs(extra)}<rect width="1920" height="1080" fill="url(#bg)"/>{body}</svg>'

def render(name, s):
    path = os.path.join(OUT, name + ".svg")
    open(path, "w").write(s)
    subprocess.run(["rsvg-convert", "-w", "1920", "-h", "1080", "-o", os.path.join(OUT, name + ".png"), path], check=True)
    os.remove(path)

# 1. Title: light ribbons flowing across a fine grid, two glows.
ribbons = ""
for i, (c, o, dy) in enumerate([(BLUE, .55, 0), (LIGHT, .35, 60), (WARM, .45, 130), (CORAL, .25, 190)]):
    ribbons += f'<path d="M -100 {700+dy} C 400 {420+dy}, 900 {980+dy}, 1400 {560+dy} S 2000 {380+dy}, 2100 {500+dy}" fill="none" stroke="{c}" stroke-opacity="{o}" stroke-width="{26-i*4}" stroke-linecap="round"/>'
render("hero", svg(grid() + f'<circle cx="1420" cy="330" r="260" fill="{BLUE}" opacity=".35" filter="url(#glow)"/><circle cx="460" cy="820" r="300" fill="{LIGHT}" opacity=".12" filter="url(#glow)"/>'
                   f'<g filter="url(#soft)" opacity=".6">{ribbons}</g>{ribbons}'
                   f'<circle cx="1420" cy="330" r="10" fill="{INK}"/><circle cx="1420" cy="330" r="44" fill="none" stroke="{INK}" stroke-opacity=".35" stroke-width="2"/>'))

# 2. Chart: routine hours per week, an invented team (values in hours).
data = [("Email triage", 6.1), ("Weekly reports", 4.3), ("Meeting notes", 3.2), ("Planning", 2.4), ("Data entry", 1.8)]
x0, base, w, gap, scale = 300, 900, 200, 90, 95
bars = ""
for i, (label, v) in enumerate(data):
    x = x0 + i * (w + gap); h = v * scale
    fill = "url(#warmg)" if i == 0 else "url(#barg)"
    bars += f'<rect x="{x}" y="{base-h}" width="{w}" height="{h}" rx="18" fill="{fill}"/>'
    bars += f'<text x="{x+w/2}" y="{base-h-28}" text-anchor="middle" font-family="{FONT}" font-size="54" font-weight="700" fill="{INK}">{v:.1f}</text>'
    bars += f'<text x="{x+w/2}" y="{base+56}" text-anchor="middle" font-family="{FONT}" font-size="34" fill="{LIGHT}">{label}</text>'
axis = f'<line x1="260" y1="{base}" x2="1720" y2="{base}" stroke="{LIGHT}" stroke-opacity=".4" stroke-width="3"/>'
render("chart", svg(grid(.05) + f'<circle cx="980" cy="520" r="420" fill="{BLUE}" opacity=".16" filter="url(#glow)"/>' + axis + bars +
                    f'<text x="260" y="170" font-family="{FONT}" font-size="36" fill="{LIGHT}" fill-opacity=".85">Hours per week on routine work · an invented team of twelve</text>'))

# 3. Flow: Brief → Plan → Do → Check, four cards joined by arrows; Do (the agent's part) lit warm.
steps = [("Brief", "you"), ("Plan", "agent"), ("Do", "agent"), ("Check", "you")]
cards = ""
for i, (name, who) in enumerate(steps):
    x = 170 + i * 420; y = 380; lit = who == "agent"
    stroke = WARM if lit else BLUE
    cards += f'<rect x="{x}" y="{y}" width="320" height="320" rx="40" fill="{NAVY2}" stroke="{stroke}" stroke-width="5"/>'
    cards += f'<circle cx="{x+160}" cy="{y+120}" r="54" fill="{stroke}" opacity=".9"/>'
    cards += f'<text x="{x+160}" y="{y+138}" text-anchor="middle" font-family="{FONT}" font-size="52" font-weight="700" fill="{NAVY}">{i+1}</text>'
    cards += f'<text x="{x+160}" y="{y+238}" text-anchor="middle" font-family="{FONT}" font-size="58" font-weight="700" fill="{INK}">{name}</text>'
    cards += f'<text x="{x+160}" y="{y+290}" text-anchor="middle" font-family="{FONT}" font-size="32" fill="{LIGHT}">{who}</text>'
    if i < 3:
        ax = x + 335
        cards += f'<path d="M {ax} {y+160} L {ax+70} {y+160}" stroke="{LIGHT}" stroke-width="6" stroke-linecap="round"/><path d="M {ax+56} {y+142} L {ax+78} {y+160} L {ax+56} {y+178}" fill="none" stroke="{LIGHT}" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>'
render("flow", svg(grid(.05) + f'<circle cx="960" cy="540" r="460" fill="{BLUE}" opacity=".16" filter="url(#glow)"/>' + cards))

# 4. Hand-over: two rings, you and the agent, overlapping where the work is reviewed.
venn = (f'<circle cx="780" cy="540" r="300" fill="{BLUE}" fill-opacity=".22" stroke="{BLUE}" stroke-width="6"/>'
        f'<circle cx="1140" cy="540" r="300" fill="{WARM}" fill-opacity=".18" stroke="{WARM}" stroke-width="6"/>'
        f'<text x="640" y="555" text-anchor="middle" font-family="{FONT}" font-size="60" font-weight="700" fill="{INK}">You</text>'
        f'<text x="640" y="610" text-anchor="middle" font-family="{FONT}" font-size="32" fill="{LIGHT}">goal · judgement</text>'
        f'<text x="1280" y="555" text-anchor="middle" font-family="{FONT}" font-size="60" font-weight="700" fill="{INK}">Agent</text>'
        f'<text x="1280" y="610" text-anchor="middle" font-family="{FONT}" font-size="32" fill="{LIGHT}">steps · speed</text>'
        f'<text x="960" y="555" text-anchor="middle" font-family="{FONT}" font-size="44" font-weight="700" fill="{INK}">Review</text>')
render("handover", svg(grid(.05) + f'<circle cx="960" cy="540" r="380" fill="{BLUE}" opacity=".15" filter="url(#glow)"/>' + venn))

# 5. Closing: a horizon with a rising warm light and lines leading to it.
lines = "".join(f'<line x1="960" y1="640" x2="{x}" y2="1080" stroke="{LIGHT}" stroke-opacity=".18" stroke-width="2"/>' for x in range(-400, 2400, 160))
render("closing", svg(f'<circle cx="960" cy="640" r="380" fill="#ffb347" opacity=".28" filter="url(#glow)"/><circle cx="960" cy="560" r="620" fill="{BLUE}" opacity=".14" filter="url(#glow)"/>'
                      f'<circle cx="960" cy="640" r="150" fill="url(#warmg)"/>'
                      f'<rect x="0" y="640" width="1920" height="440" fill="{NAVY}"/>{lines}'
                      f'<line x1="0" y1="640" x2="1920" y2="640" stroke="{WARM}" stroke-opacity=".7" stroke-width="3"/>'))
print("made:", ", ".join(sorted(f for f in os.listdir(OUT) if f.endswith(".png"))))
