// Compose the App Store artwork: node store/render.mjs SCREENS_DIR OUT_DIR
// SCREENS_DIR holds the store-*.png files made by scripts/simulator.sh. Needs Google Chrome.
import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { pathToFileURL } from 'node:url'

const [screens, out] = process.argv.slice(2).map(p => resolve(p))
const chrome = process.env.CHROME ?? 'google-chrome'
const font = pathToFileURL(join(import.meta.dirname, 'Nunito.ttf'))
const shots = [
  ['asleep', 'Stop scrolling, or your pet falls asleep', 'Extra minutes use up their energy', 'night'],
  ['limits', 'Set daily limits that fit you', 'For whole categories or single apps', 'mint'],
  ['today', 'Focus together', 'Block your apps until the timer ends', 'sky'],
  ['breeds', 'Pick from 100 dogs and cats', '50 breeds of each', 'sun'],
  ['editor', 'Make them look like yours', 'Change the coat, ears and pattern', 'coral'],
  ['activity', 'See how your week went', 'Scrolling and focus, day by day', 'mint'],
]
const themes = {
  night: ['#4b3f72', '#1f3350', '#fff6df', '#d9d3ee'],
  mint: ['#d9f3e2', '#9fd9b8', '#1a4030', '#3c6b55'],
  sky: ['#c9ecfb', '#8fd0ee', '#17394a', '#34606f'],
  sun: ['#fff0c2', '#f9cf73', '#4a3312', '#7a5a25'],
  coral: ['#ffe3d6', '#f8b39a', '#54281c', '#87503f'],
}
mkdirSync(out, { recursive: true })
const work = mkdtempSync(join(tmpdir(), 'paws-store-'))
let index = 0
for (const [name, title, subtitle, theme] of shots) {
  index++
  const image = join(screens, `store-${name}.png`)
  if (!existsSync(image)) throw new Error(`Missing ${image}`)
  const [top, bottom, ink, soft] = themes[theme]
  const stars = theme === 'night'
    ? Array.from({ length: 46 }, (_, i) => `<circle cx="${(i * 397) % 1320}" cy="${(i * 263) % 1500}" r="${2 + (i % 4)}" fill="#fff" opacity="${0.25 + (i % 5) / 9}"/>`).join('')
    : '<g fill="#fff" opacity=".45"><ellipse cx="120" cy="820" rx="230" ry="70"/><ellipse cx="190" cy="770" rx="120" ry="80"/><ellipse cx="1230" cy="190" rx="230" ry="62"/><ellipse cx="1170" cy="145" rx="110" ry="72"/></g>'
  const html = `<!doctype html><meta charset="utf-8"><style>
@font-face{font-family:N;src:url(${font});font-weight:200 1000}
*{box-sizing:border-box;margin:0}
body{width:1320px;height:2868px;overflow:hidden;position:relative;background:linear-gradient(${top},${bottom});font-family:N;text-align:center;color:${ink}}
svg{position:absolute;inset:0}
header{position:absolute;top:0;left:80px;right:80px;height:690px;display:flex;flex-direction:column;justify-content:center;gap:30px;padding-top:50px}
h1{font-size:124px;line-height:1.04;font-weight:900;letter-spacing:-2.5px;text-wrap:balance}
p{font-size:54px;font-weight:700;color:${soft};text-wrap:balance}
.phone{position:absolute;top:720px;left:150px;width:1020px;padding:24px;border-radius:168px;background:#17191c;box-shadow:0 0 0 5px #4b5157,0 50px 110px #0005}
.phone img{display:block;width:100%;border-radius:146px}
.island{position:absolute;top:56px;left:50%;width:272px;height:80px;margin-left:-136px;border-radius:40px;background:#000}
</style><svg width="1320" height="2868">${stars}<path d="M0 2300Q360 2090 760 2250T1320 2170V2868H0Z" fill="${theme === 'night' ? '#2d5061' : '#58b080'}" opacity=".55"/><path d="M0 2540Q420 2370 820 2510T1320 2450V2868H0Z" fill="${theme === 'night' ? '#1d3b4c' : '#3f9668'}" opacity=".7"/></svg>
<header><h1>${title}</h1><p>${subtitle}</p></header><div class="phone"><img src="${pathToFileURL(image)}"><div class="island"></div></div>`
  const page = join(work, `${name}.html`)
  writeFileSync(page, html)
  execFileSync(chrome, ['--headless=new', '--no-sandbox', '--hide-scrollbars', '--allow-file-access-from-files', '--force-device-scale-factor=1',
    '--window-size=1320,2868', '--virtual-time-budget=3000', `--screenshot=${join(out, `${index}-${name}.png`)}`, pathToFileURL(page).href], { stdio: 'ignore' })
}
rmSync(work, { recursive: true, force: true })
