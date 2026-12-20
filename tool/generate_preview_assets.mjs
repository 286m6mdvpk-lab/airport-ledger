import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const library = path.join(root, 'preview', 'asset_library');
const backgroundsDir = path.join(library, 'backgrounds');
const cartoonsDir = path.join(library, 'cartoons');
fs.mkdirSync(backgroundsDir, { recursive: true });
fs.mkdirSync(cartoonsDir, { recursive: true });

const manifest = { backgrounds: {}, cartoons: {} };

function writeBackground(theme, id, label, body) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 780 1688" role="img" aria-label="${label}">${body}</svg>`;
  fs.writeFileSync(path.join(backgroundsDir, id + '.svg'), svg, 'utf8');
  manifest.backgrounds[theme] ||= [];
  manifest.backgrounds[theme].push({
    id,
    label,
    path: `asset_library/backgrounds/${id}.svg`,
  });
}

function writeCartoon(theme, id, label, body) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" role="img" aria-label="${label}">${body}</svg>`;
  fs.writeFileSync(path.join(cartoonsDir, id + '.svg'), svg, 'utf8');
  manifest.cartoons[theme] ||= [];
  manifest.cartoons[theme].push({
    id,
    label,
    path: `asset_library/cartoons/${id}.svg`,
  });
}

const defs = {
  elden: `<defs>
    <radialGradient id="sky" cx="73%" cy="17%" r="90%"><stop stop-color="#51452e"/><stop offset=".35" stop-color="#24231f"/><stop offset="1" stop-color="#0b0f15"/></radialGradient>
    <radialGradient id="gold"><stop stop-color="#fff0b5"/><stop offset=".55" stop-color="#d9af52"/><stop offset="1" stop-color="#8d6927" stop-opacity="0"/></radialGradient>
    <filter id="glow"><feGaussianBlur stdDeviation="7" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
    <filter id="soft"><feGaussianBlur stdDeviation="22"/></filter>
    <path id="spark" d="M0-7L2-2L7 0L2 2L0 7L-2 2L-7 0L-2-2Z"/>
  </defs>`,
  spider: `<defs>
    <pattern id="dots" width="12" height="12" patternUnits="userSpaceOnUse"><circle cx="6" cy="6" r="2.8" fill="#11151c" opacity=".22"/></pattern>
    <pattern id="dotsPink" width="10" height="10" patternUnits="userSpaceOnUse"><circle cx="5" cy="5" r="2.5" fill="#eb2f64" opacity=".28"/></pattern>
    <filter id="pop"><feDropShadow dx="8" dy="8" stdDeviation="0" flood-color="#090b0f"/></filter>
  </defs>`,
  sanrio: `<defs>
    <linearGradient id="pastel" x2="0" y2="1"><stop stop-color="#fff8df"/><stop offset=".55" stop-color="#f6f3ff"/><stop offset="1" stop-color="#dff5ff"/></linearGradient>
    <linearGradient id="candy" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#8ed9ef"/><stop offset="1" stop-color="#f29abd"/></linearGradient>
    <pattern id="stripe" width="58" height="58" patternUnits="userSpaceOnUse" patternTransform="rotate(-28)"><rect width="22" height="58" fill="#8ed9ef" opacity=".2"/><rect x="36" width="12" height="58" fill="#ee6fa1" opacity=".15"/></pattern>
    <filter id="shadow"><feDropShadow dx="0" dy="10" stdDeviation="9" flood-color="#9c7187" flood-opacity=".2"/></filter>
  </defs>`,
  minecraft: `<defs>
    <linearGradient id="mcsky" x2="0" y2="1"><stop stop-color="#66b9eb"/><stop offset=".68" stop-color="#e4f7ff"/></linearGradient>
    <pattern id="dirt" width="42" height="36" patternUnits="userSpaceOnUse"><rect width="42" height="36" fill="#855624"/><rect width="17" height="8" fill="#a36e32" opacity=".72"/><rect x="25" y="15" width="12" height="8" fill="#5d3a1c" opacity=".75"/><rect x="6" y="27" width="21" height="7" fill="#704722" opacity=".76"/></pattern>
    <pattern id="obsidian" width="44" height="44" patternUnits="userSpaceOnUse"><rect width="44" height="44" fill="#151120"/><rect width="17" height="11" fill="#2b2340"/><rect x="24" y="19" width="13" height="13" fill="#231b35"/></pattern>
  </defs>`,
  rose: `<defs>
    <linearGradient id="paper" x2="0" y2="1"><stop stop-color="#fffdfb"/><stop offset=".6" stop-color="#fff4f5"/><stop offset="1" stop-color="#f7dfe5"/></linearGradient>
    <linearGradient id="metal" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#b9183f" stop-opacity=".12"/><stop offset=".48" stop-color="#f5d2dc"/><stop offset=".63" stop-color="#c5a064" stop-opacity=".38"/><stop offset="1" stop-color="#b9183f" stop-opacity=".09"/></linearGradient>
    <filter id="rglow"><feGaussianBlur stdDeviation="10"/></filter>
  </defs>`,
};

function eldenLines(x, y, scale = 1, color = '#f2d88f') {
  return `<g transform="translate(${x} ${y}) scale(${scale})" fill="none" stroke="${color}" stroke-linecap="square">
    <circle r="138" stroke-width="7"/><circle r="119" stroke-width="2" opacity=".75"/>
    <ellipse rx="145" ry="214" stroke-width="6" transform="rotate(-20)"/>
    <ellipse rx="145" ry="214" stroke-width="5" transform="rotate(24)"/>
    <path d="M0-188V190M-68-52H68M-64 29H64M-73-108V-14M73-108V-14" stroke-width="5"/>
    <path d="M-92 80l17-17M92 80l-17-17M-38 121H38" stroke-width="4"/>
  </g>`;
}

function eldenTree(x, y, scale = 1, opacity = 0.45) {
  return `<g transform="translate(${x} ${y}) scale(${scale})" fill="none" stroke="#d8b45e" stroke-width="8" opacity="${opacity}" filter="url(#glow)">
    <path d="M0 360V0M0 66L-118-26M0 94L132-12M0 138L-150 28M0 176L166 48M0 216L-168 85M0 252L178 109M0 292L-130 205M0 292L142 196"/>
    <path d="M-86 0l24-25 18 24M98 8l19-24 21 27M-116 116l22-24 22 27M125 132l20-24 20 28" stroke-width="4"/>
  </g>`;
}

const eldenSky = (variant = 0) => `
  ${defs.elden}<rect width="780" height="1688" fill="url(#sky)"/>
  <ellipse cx="${variant % 2 ? 250 : 575}" cy="${variant % 2 ? 260 : 330}" rx="220" ry="230" fill="#06090d" opacity=".55"/>
  <ellipse cx="${variant % 2 ? 250 : 575}" cy="${variant % 2 ? 260 : 330}" rx="195" ry="195" fill="url(#gold)" opacity=".24" filter="url(#soft)"/>
  <path d="M0 1500H65V1440H128V1492H192V1400H265V1484H328V1420H402V1510H470V1455H535V1500H612V1420H690V1514H780V1688H0Z" fill="#080a0d" opacity=".82"/>
`;

writeBackground('eldenRing', 'elden_great_rune', '大法环与王城', `
  ${eldenSky(0)}
  ${eldenLines(545, 345, 1.28)}
  ${eldenTree(310, 1090, 1.05, 0.28)}
  <ellipse cx="360" cy="1530" rx="380" ry="100" fill="#b79b60" opacity=".12" filter="url(#soft)"/>
  ${['92,300','210,460','684,590','95,870','642,940'].map((p,i)=>`<use href="#spark" transform="translate(${p}) scale(${.65+i*.1})" fill="#f7db8b" opacity=".45"/>`).join('')}
`);

writeBackground('eldenRing', 'elden_golden_tree', '黄金树圣域', `
  ${eldenSky(1)}
  ${eldenTree(392, 930, 1.32, 0.54)}
  ${eldenLines(210, 360, .62, '#dbbe72')}
  <ellipse cx="390" cy="1560" rx="410" ry="135" fill="#d6b361" opacity=".13" filter="url(#soft)"/>
  <g fill="#f5d987" opacity=".48"><circle cx="140" cy="560" r="3"/><circle cx="600" cy="690" r="4"/><circle cx="680" cy="480" r="2"/><circle cx="70" cy="890" r="3"/></g>
`);

writeBackground('eldenRing', 'elden_moon_academy', '月夜学院', `
  ${defs.elden}<rect width="780" height="1688" fill="#0d122b"/>
  <rect width="780" height="1688" fill="url(#sky)" opacity=".38"/>
  <circle cx="590" cy="250" r="126" fill="#798bdd" opacity=".25"/><circle cx="590" cy="250" r="108" fill="#a7b4fa" opacity=".17"/>
  <g fill="none" stroke="#837bb5" stroke-width="10" opacity=".5">
    <path d="M60 850V510Q100 360 140 510V850M235 850V455Q280 292 325 455V850M445 850V480Q490 320 535 480V850M630 850V520Q675 385 720 520V850"/>
    <path d="M0 850H780M80 720H700"/>
  </g>
  <g fill="none" stroke="#6a8ccb" opacity=".27"><circle cx="390" cy="1240" r="90"/><circle cx="390" cy="1240" r="150"/><circle cx="390" cy="1240" r="220"/></g>
  <g fill="#c7d2ff" opacity=".5"><circle cx="122" cy="310" r="3"/><circle cx="280" cy="180" r="2"/><circle cx="688" cy="470" r="3"/><circle cx="520" cy="620" r="2"/></g>
`);

writeBackground('eldenRing', 'elden_grace_path', '赐福古道', `
  ${eldenSky(1)}
  ${eldenTree(590, 1020, .95, .34)}
  <path d="M390 1688C330 1450 430 1310 360 1110C320 990 420 910 450 820" fill="none" stroke="#e0bd64" stroke-width="28" opacity=".17" filter="url(#soft)"/>
  <path d="M390 1688C330 1450 430 1310 360 1110C320 990 420 910 450 820" fill="none" stroke="#f2d27c" stroke-width="4" stroke-dasharray="24 30" opacity=".64" filter="url(#glow)"/>
  <g fill="#090b0e" opacity=".78"><path d="M0 1430H125V1360H190V1460H0ZM575 1460H690V1360H780V1688H545Z"/></g>
  <g transform="translate(470 720) scale(.45)">${eldenLines(0,0,1,'#e8c873').replace(/^<g /,'<g opacity=".5" ')}</g>
`);

function maskSvg(center, scale, primary, secondary, outline = '#090b0f') {
  return `<g transform="translate(${center}) scale(${scale})">
    <path d="M0-82Q-76-62-65 21Q-48 75 0 88Q48 75 65 21Q76-62 0-82Z" fill="${primary}" stroke="${outline}" stroke-width="8"/>
    <path d="M-53-10Q0-35 53-10Q43 49 0 64Q-43 49-53-10Z" fill="${secondary}" stroke="${outline}" stroke-width="7"/>
    <path d="M-9 1Q-26-18-46-1Q-33 19-10 12ZM9 1Q26-18 46-1Q33 19 10 12Z" fill="#fff" stroke="${outline}" stroke-width="5"/>
  </g>`;
}

writeBackground('spiderverse', 'spider_multiverse', '纵横宇宙分镜', `
  ${defs.spider}<rect width="780" height="1688" fill="#f6f0e7"/>
  <path d="M360 0H780V940Z" fill="#51c5eb" opacity=".30"/><path d="M0 0H290L0 500Z" fill="#eb2f64" opacity=".25"/>
  <path d="M520 50H710L610 330H400Z" fill="url(#dots)"/><path d="M0 650L780 320V760L0 1130Z" fill="#ffcc35" opacity=".23"/>
  <path d="M0 880L320 720L430 1688H0Z" fill="url(#dotsPink)"/>
  <g stroke="#11151c" stroke-width="5" opacity=".3"><path d="M35 1688L170 0M35 1688L430 90M35 1688L680 380M35 1688L755 860"/></g>
  ${maskSvg('615,360',1.35,'#1768d5','#eb2f64')}
  ${maskSvg('460,560',.88,'#ffffff','#eb2f64')}
  <g transform="translate(85 245) rotate(-7)" filter="url(#pop)"><path d="M0 0H230L250 70H194L162 116L143 70H0Z" fill="#fffdf4" stroke="#11151c" stroke-width="11"/><text x="26" y="57" font-family="Impact,sans-serif" font-size="52" fill="#eb2f64">THWIP!</text></g>
`);

writeBackground('spiderverse', 'spider_city_swing', '屋顶漫画城', `
  ${defs.spider}<rect width="780" height="1688" fill="#111827"/>
  <rect width="780" height="920" fill="#2b416f"/><circle cx="590" cy="300" r="205" fill="#40c9e5" opacity=".22"/>
  <path d="M0 1060H82V720H160V1010H235V610H330V930H405V760H500V1010H575V670H675V970H780V1688H0Z" fill="#0a0e16"/>
  <g fill="#ffda3d"><rect x="100" y="800" width="20" height="26"/><rect x="125" y="850" width="20" height="26"/><rect x="265" y="700" width="20" height="26"/><rect x="295" y="770" width="20" height="26"/><rect x="615" y="750" width="20" height="26"/><rect x="650" y="835" width="20" height="26"/></g>
  <g fill="none" stroke="#f9f7ef" stroke-width="4" opacity=".42"><path d="M35 1688L160 450M35 1688L390 520M35 1688L720 650M35 1688L755 1100"/><path d="M35 1500Q210 1370 260 490M35 1320Q390 1230 600 650M35 1130Q500 1060 755 1200"/></g>
  ${maskSvg('610,390',1.08,'#20242d','#f4f6fa')}
  <path d="M70 1290L500 760" stroke="#eb2f64" stroke-width="12" opacity=".82"/>
  <g transform="translate(80 450)"><rect width="190" height="130" fill="#ffce35" stroke="#11151c" stroke-width="9"/><text x="18" y="60" font-family="Impact,sans-serif" font-size="42" fill="#11151c">JUMP!</text><text x="18" y="101" font-family="Impact,sans-serif" font-size="42" fill="#eb2f64">HIGH!</text></g>
`);

writeBackground('spiderverse', 'spider_portal_burst', '传送门爆发', `
  ${defs.spider}<rect width="780" height="1688" fill="#f8f1e6"/>
  <circle cx="430" cy="710" r="330" fill="#121726"/><circle cx="430" cy="710" r="283" fill="#49397c"/>
  <g fill="none" stroke="#58d7ec" stroke-width="15"><ellipse cx="430" cy="710" rx="315" ry="368" transform="rotate(18 430 710)"/><ellipse cx="430" cy="710" rx="250" ry="390" stroke="#eb2f64" transform="rotate(-22 430 710)"/></g>
  <path d="M0 920L780 520V870L0 1270Z" fill="#ffcf35" opacity=".25"/><path d="M0 1120L780 760V1180L0 1540Z" fill="url(#dots)"/>
  ${maskSvg('430,690',1.55,'#473a78','#52d9ee')}
  <g stroke="#11151c" stroke-width="10"><path d="M40 1660L260 360M750 1660L520 350"/></g>
`);

writeBackground('spiderverse', 'spider_newsprint', '报纸分镜', `
  ${defs.spider}<rect width="780" height="1688" fill="#f4efe3"/>
  <g transform="rotate(-3 390 844)"><rect x="-20" y="90" width="820" height="1450" fill="#fffdf4" stroke="#11151c" stroke-width="12"/>
    <rect x="40" y="140" width="700" height="72" fill="#11151c"/><text x="76" y="193" font-family="Georgia,serif" font-size="48" font-weight="900" fill="#fffdf4">DAILY SIGNAL</text>
    <rect x="40" y="260" width="330" height="390" fill="url(#dots)" stroke="#11151c" stroke-width="8"/><rect x="405" y="260" width="335" height="390" fill="#52cae9" stroke="#11151c" stroke-width="8"/>
    ${maskSvg('570,455',.95,'#1768d5','#eb2f64')}
    <g stroke="#11151c" stroke-width="12" opacity=".55"><path d="M45 710H735M45 760H735M45 810H735M45 860H735M45 910H735M45 960H735"/></g>
    <path d="M50 1070L265 860H520L730 1070H590L500 980H270L180 1070Z" fill="#eb2f64" stroke="#11151c" stroke-width="10"/>
    <g transform="translate(315 1120)">${maskSvg('0,0',.72,'#ffffff','#eb2f64')}</g>
  </g>
`);

function cuteFace(x, y, scale, type = 0, bow = true) {
  const fill = ['#fffdfc','#28222f','#d9f4ff','#f6a9c9'][type % 4];
  let ears = '';
  if (type % 4 === 0) ears = `<path d="M-44-38L-31-88L-12-55M44-38L31-88L12-55" fill="#fffdfc" stroke="#5a444c" stroke-width="5"/>`;
  if (type % 4 === 1) ears = `<path d="M-58-38L-32-112L-15-72L0-94L15-72L32-112L58-38Z" fill="#28222f"/>`;
  if (type % 4 === 2) ears = `<ellipse cx="-67" cy="-8" rx="18" ry="58" fill="#98daf2"/><ellipse cx="67" cy="-8" rx="18" ry="58" fill="#98daf2"/>`;
  if (type % 4 === 3) ears = `<path d="M-45-49L-59-98L-20-74M45-49L59-98L20-74" fill="none" stroke="#f2a4c6" stroke-width="15"/>`;
  const ribbon = bow ? `<g transform="translate(60 -48) rotate(8)"><path d="M0 0C-42-42-72-8 0 13ZM0 0C42-42 72-8 0 13Z" fill="#ed5b94"/><circle r="10" fill="#ed5b94"/></g>` : '';
  return `<g transform="translate(${x} ${y}) scale(${scale})" filter="url(#shadow)">
    ${ears}<circle cx="0" cy="15" r="72" fill="${fill}" stroke="#5a444c" stroke-width="7"/>
    <ellipse cx="-24" cy="4" rx="8" ry="13" fill="#3b3037"/><ellipse cx="24" cy="4" rx="8" ry="13" fill="#3b3037"/>
    <ellipse cx="0" cy="29" rx="14" ry="9" fill="#ffc75a"/><path d="M-22 48Q0 62 22 48" fill="none" stroke="#5a444c" stroke-width="5" stroke-linecap="round"/>${ribbon}
  </g>`;
}

function candyCloud(x, y, s = 1, color = '#fff') {
  return `<g transform="translate(${x} ${y}) scale(${s})" fill="${color}" opacity=".92"><ellipse cx="-52" cy="12" rx="58" ry="30"/><ellipse cx="0" cy="-7" rx="70" ry="48"/><ellipse cx="62" cy="13" rx="58" ry="30"/><rect x="-104" y="9" width="212" height="38" rx="19"/></g>`;
}

writeBackground('sanrio', 'sanrio_candy_park', '糖果乐园', `
  ${defs.sanrio}<rect width="780" height="1688" fill="url(#pastel)"/>
  ${candyCloud(150,220,1.05)}${candyCloud(650,340,.88)}
  <path d="M0 1260Q390 1130 780 1300V1688H0Z" fill="url(#stripe)"/>
  <g transform="translate(390 900)" filter="url(#shadow)">
    <path d="M-230 260V-30Q-230-180-120-230V260ZM230 260V-30Q230-180 120-230V260Z" fill="#fff9fd" stroke="#f1a6c6" stroke-width="12"/>
    <path d="M-250-40Q0-210 250-40" fill="none" stroke="#f1a6c6" stroke-width="16"/>
    <circle cx="0" cy="-125" r="82" fill="#fff" stroke="#f1a6c6" stroke-width="12"/><path d="M0-40V260" stroke="#f1a6c6" stroke-width="12"/>
  </g>
  ${cuteFace(135,1220,1.18,0,true)}${cuteFace(650,1190,1.05,1,true)}${cuteFace(485,1430,.86,2,false)}
  <g fill="#ffca58"><path d="M90 620l18 36 40 6-29 28 7 40-36-19-36 19 7-40-29-28 40-6z"/></g>
  <g fill="#ec5e96"><circle cx="670" cy="690" r="12"/><circle cx="125" cy="820" r="9"/></g>
`);

writeBackground('sanrio', 'sanrio_cloud_picnic', '云端野餐', `
  ${defs.sanrio}<rect width="780" height="1688" fill="url(#pastel)"/>
  ${candyCloud(120,200,1.1)}${candyCloud(650,160,.9)}${candyCloud(440,480,1.25)}${candyCloud(110,720,.84)}
  <g fill="none" stroke="#ee6c9f" stroke-width="10" opacity=".65"><path d="M0 1160Q195 1040 390 1160T780 1160V1688H0Z" fill="#fff8e9"/></g>
  ${cuteFace(205,1010,1.22,2,false)}${cuteFace(580,1090,1.18,3,true)}${cuteFace(390,1380,1.08,0,true)}
  <g fill="#ffcb59"><circle cx="90" cy="930" r="15"/><circle cx="690" cy="870" r="18"/><circle cx="660" cy="520" r="10"/><circle cx="100" cy="560" r="9"/></g>
  <g transform="translate(390 760)"><ellipse cx="-70" cy="0" rx="76" ry="46" fill="#ec5d94"/><ellipse cx="70" cy="0" rx="76" ry="46" fill="#ec5d94"/><circle r="27" fill="#f27ba9"/></g>
`);

writeBackground('sanrio', 'sanrio_ribbon_room', '蝴蝶结衣帽间', `
  ${defs.sanrio}<rect width="780" height="1688" fill="#fff4f9"/>
  <rect x="42" y="160" width="696" height="1380" rx="56" fill="#fffdfd" stroke="#f1a9c8" stroke-width="14"/>
  <path d="M120 160V950Q120 1090 240 1150M660 160V950Q660 1090 540 1150" fill="none" stroke="#f4b4d0" stroke-width="28"/>
  <g fill="none" stroke="#e95d94" stroke-width="20" opacity=".25"><circle cx="390" cy="740" r="250"/><circle cx="390" cy="740" r="160"/></g>
  <g transform="translate(390 600)" filter="url(#shadow)"><path d="M0 0C-190-190-320-35 0 60ZM0 0C190-190 320-35 0 60Z" fill="#ee6098" stroke="#a84269" stroke-width="10"/><circle cy="30" r="42" fill="#f37eaa" stroke="#a84269" stroke-width="10"/></g>
  ${cuteFace(190,1290,1.02,0,true)}${cuteFace(590,1290,1.02,3,true)}
  <g fill="#ffca59"><path d="M95 360l17 34 38 5-28 27 7 38-34-18-34 18 7-38-28-27 38-5z"/><path d="M685 360l17 34 38 5-28 27 7 38-34-18-34 18 7-38-28-27 38-5z"/></g>
`);

writeBackground('sanrio', 'sanrio_strawberry_stage', '草莓彩虹舞台', `
  ${defs.sanrio}<rect width="780" height="1688" fill="#fff8e6"/>
  <g fill="none" stroke-width="34" opacity=".5"><path d="M95 1040Q390 430 685 1040" stroke="#f08aad"/><path d="M145 1040Q390 530 635 1040" stroke="#ffcb59"/><path d="M195 1040Q390 630 585 1040" stroke="#78cdea"/></g>
  ${candyCloud(120,230,.85)}${candyCloud(660,300,.95)}
  ${cuteFace(140,1200,1.12,0,true)}${cuteFace(390,1080,1.26,1,true)}${cuteFace(650,1210,1.08,2,false)}
  <g transform="translate(390 520)"><path d="M-30-95Q0-160 30-95Q80-70 0 55Q-80-70-30-95Z" fill="#ee4d5c" stroke="#a62c3d" stroke-width="10"/><path d="M0-120L-34-150L-8-145L6-178L22-145L48-150L24-116Z" fill="#58a94e"/><g fill="#ffe7a3"><circle cx="-25" cy="-20" r="6"/><circle cx="20" cy="-10" r="6"/><circle cx="-4" cy="10" r="6"/></g></g>
  <g fill="#ec5e96"><circle cx="80" cy="760" r="13"/><circle cx="700" cy="700" r="15"/><circle cx="650" cy="930" r="9"/></g>
`);

function blockCloud(x, y, s = 1) {
  return `<g transform="translate(${x} ${y}) scale(${s})" fill="#fff"><rect x="34" width="120" height="28"/><rect y="28" width="205" height="34"/><rect x="138" y="12" width="72" height="28"/></g>`;
}

function enderman(x, y, s = 1) {
  return `<g transform="translate(${x} ${y}) scale(${s})" fill="#14131a"><rect width="60" height="54"/><rect x="12" y="64" width="36" height="118"/><rect x="8" y="182" width="12" height="92"/><rect x="39" y="182" width="12" height="92"/><rect x="-18" y="74" width="12" height="112"/><rect x="64" y="74" width="12" height="112"/><rect x="12" y="25" width="15" height="5" fill="#d568f4"/><rect x="35" y="25" width="15" height="5" fill="#d568f4"/></g>`;
}

function blockDragon(x, y, s = 1) {
  return `<g transform="translate(${x} ${y}) scale(${s})" fill="#19151e"><rect x="42" y="22" width="76" height="38"/><rect x="-56" y="2" width="72" height="18"/><rect x="128" y="2" width="72" height="18"/><rect x="-7" y="18" width="39" height="16"/><rect x="126" y="18" width="40" height="16"/><rect x="56" y="26" width="10" height="6" fill="#d568f4"/><rect x="96" y="26" width="10" height="6" fill="#d568f4"/></g>`;
}

writeBackground('minecraft', 'minecraft_block_meadow', '方块原野', `
  ${defs.minecraft}<rect width="780" height="1688" fill="url(#mcsky)"/>
  ${blockCloud(75,160,1.1)}${blockCloud(545,250,1.25)}${blockCloud(120,470,.8)}
  <g transform="translate(470 610) rotate(-8)">${blockDragon(0,0,1.45)}</g>${enderman(104,640,1.15)}
  <rect y="1320" width="780" height="368" fill="url(#dirt)"/>
  <path d="M0 1295H35V1320H78V1295H125V1320H175V1295H220V1320H270V1295H320V1320H370V1295H420V1320H470V1295H520V1320H570V1295H620V1320H675V1295H720V1320H780V1688H0Z" fill="#5faf42"/>
  <rect y="1320" width="780" height="24" fill="#3b772b"/>
`);

writeBackground('minecraft', 'minecraft_end_portal', '末地传送门', `
  ${defs.minecraft}<rect width="780" height="1688" fill="#100d18"/>
  <path d="M0 1460L120 1360H185L260 1470H340L405 1350H470L545 1450H625L700 1340H780V1688H0Z" fill="url(#obsidian)"/>
  <g transform="translate(390 910)">
    <ellipse rx="310" ry="255" fill="#20172f" stroke="#7d4ab0" stroke-width="28"/>
    <ellipse rx="250" ry="202" fill="#4b2471" stroke="#cb70ff" stroke-width="12" opacity=".88"/>
    <ellipse rx="178" ry="142" fill="#160b28"/><ellipse rx="102" ry="79" fill="#0b0712"/>
    <g fill="#e37cff"><circle cx="-185" cy="-20" r="8"/><circle cx="190" cy="38" r="7"/><circle cx="42" cy="-142" r="6"/><circle cx="-52" cy="138" r="7"/></g>
  </g>
  ${enderman(86,810,1.05)}${enderman(575,920,1.2)}
  <g fill="#c485ff" opacity=".55"><rect x="128" y="360" width="8" height="8"/><rect x="636" y="470" width="10" height="10"/><rect x="584" y="210" width="7" height="7"/><rect x="210" y="196" width="6" height="6"/></g>
`);

writeBackground('minecraft', 'minecraft_pixel_village', '像素村庄', `
  ${defs.minecraft}<rect width="780" height="1688" fill="url(#mcsky)"/>
  ${blockCloud(55,170,1)}${blockCloud(470,250,1.15)}
  <g transform="translate(0 770)">
    <rect x="60" y="250" width="190" height="180" fill="#a36f3d" stroke="#34281d" stroke-width="12"/><path d="M40 255L155 130L270 255Z" fill="#8e3e32" stroke="#34281d" stroke-width="12"/>
    <rect x="125" y="330" width="54" height="100" fill="#4f3420"/><rect x="87" y="292" width="36" height="38" fill="#7ed3ef"/><rect x="185" y="292" width="36" height="38" fill="#7ed3ef"/>
    <rect x="405" y="235" width="265" height="220" fill="#a97843" stroke="#34281d" stroke-width="12"/><path d="M380 240L535 100L690 240Z" fill="#985143" stroke="#34281d" stroke-width="12"/>
    <rect x="505" y="340" width="64" height="115" fill="#4f3420"/><rect x="440" y="290" width="46" height="48" fill="#7ed3ef"/><rect x="590" y="290" width="46" height="48" fill="#7ed3ef"/>
  </g>
  <rect y="1220" width="780" height="468" fill="url(#dirt)"/><path d="M0 1196H780V1240H0Z" fill="#5eae43"/><rect y="1240" width="780" height="25" fill="#3a752a"/>
  ${enderman(655,790,.9)}
`);

writeBackground('minecraft', 'minecraft_cave_light', '矿洞晶光', `
  ${defs.minecraft}<rect width="780" height="1688" fill="#17171b"/>
  <g fill="url(#obsidian)"><path d="M0 0H780V190H655V330H540V150H190V300H0Z"/><path d="M0 1688H780V1420H620V1290H480V1430H260V1330H0Z"/><rect x="0" y="180" width="105" height="500"/><rect x="670" y="210" width="110" height="560"/></g>
  <ellipse cx="390" cy="810" rx="250" ry="320" fill="#3f65c5" opacity=".15"/>
  <g transform="translate(390 835) rotate(12)"><rect x="-130" y="-92" width="260" height="184" fill="#42d9ea" stroke="#133b4b" stroke-width="18"/><path d="M-130-92L-70-150H190L130-92ZM130 92L190 30V-150M-130-92V82L-70 145M0-92V92M-130 0H130" fill="none" stroke="#b9f7ff" stroke-width="14"/></g>
  <g fill="#ff8f36"><rect x="0" y="1480" width="780" height="208"/><rect x="70" y="1390" width="90" height="90"/><rect x="620" y="1350" width="120" height="130"/></g>
  <g fill="#66d8ff" opacity=".58"><rect x="94" y="480" width="10" height="10"/><rect x="647" y="560" width="14" height="14"/><rect x="565" y="340" width="7" height="7"/></g>
`);

function roseRings(cx, cy, scale = 1, angle = 35, color = '#b9183f', gold = '#c7a46a') {
  return `<g transform="translate(${cx} ${cy}) rotate(${angle}) scale(${scale})" fill="none">
    <rect x="-170" y="-170" width="340" height="340" stroke="${color}" stroke-width="18" opacity=".18"/>
    <rect x="-134" y="-134" width="268" height="268" stroke="${gold}" stroke-width="5" opacity=".48"/>
    <rect x="-92" y="-92" width="184" height="184" stroke="${color}" stroke-width="3" opacity=".34"/>
    <circle r="196" stroke="${color}" stroke-width="5" opacity=".34" stroke-dasharray="250 70"/>
    <circle r="226" stroke="${gold}" stroke-width="2" opacity=".48" stroke-dasharray="54 14"/>
  </g>`;
}

writeBackground('rose', 'rose_couture_ring', '高定金属环', `
  ${defs.rose}<rect width="780" height="1688" fill="url(#paper)"/>
  <path d="M470 0H780V470L660 350Z" fill="url(#metal)"/>
  <g stroke="#c6a26a" stroke-width="3" opacity=".28"><path d="M-200 1688L980 0M-100 1688L1080 0M0 1688L1180 0"/></g>
  ${roseRings(565,330,1.2,36)}
  <path d="M0 1460L780 950V1080L0 1590Z" fill="#b9183f" opacity=".10"/>
  <circle cx="115" cy="1320" r="180" fill="#c6a26a" opacity=".15" filter="url(#rglow)"/>
`);

writeBackground('rose', 'rose_prism_bloom', '全息玫瑰', `
  ${defs.rose}<rect width="780" height="1688" fill="url(#paper)"/>
  <g fill="none" stroke-linecap="square"><circle cx="430" cy="560" r="300" stroke="#b9183f" stroke-width="5" opacity=".22" stroke-dasharray="180 60"/><circle cx="430" cy="560" r="230" stroke="#c6a26a" stroke-width="4" opacity=".48"/><circle cx="430" cy="560" r="150" stroke="#e25678" stroke-width="12" opacity=".2"/>
    <path d="M430 260C250 330 220 660 430 880C640 660 610 330 430 260Z" stroke="#d53458" stroke-width="14" opacity=".32"/><path d="M430 330C310 430 320 660 430 800C540 660 550 430 430 330Z" stroke="#c7a46a" stroke-width="7" opacity=".58"/>
  </g>
  <path d="M0 1230L780 720V990L0 1500Z" fill="url(#metal)"/>
  <g fill="#b9183f" opacity=".16"><circle cx="95" cy="300" r="90"/><circle cx="670" cy="1180" r="140"/></g>
  <path d="M80 1688L430 860L700 1688Z" fill="#c6a26a" opacity=".10"/>
`);

writeBackground('rose', 'rose_scarlet_ribbon', '绯红丝带', `
  ${defs.rose}<rect width="780" height="1688" fill="#fffaf8"/>
  <g fill="none"><path d="M-80 0C230 210 210 520 30 720C-150 920-70 1270 230 1480" stroke="#b9183f" stroke-width="72" opacity=".16"/><path d="M860 160C560 350 610 640 780 850C940 1040 840 1380 580 1580" stroke="#e9a8b8" stroke-width="92" opacity=".34"/>
    <path d="M-80 0C230 210 210 520 30 720C-150 920-70 1270 230 1480" stroke="#c6a26a" stroke-width="7" opacity=".55"/><path d="M860 160C560 350 610 640 780 850C940 1040 840 1380 580 1580" stroke="#b9183f" stroke-width="6" opacity=".44"/>
  </g>
  ${roseRings(250,420,.72,16,'#b9183f','#c7a46a')}${roseRings(580,1280,.62,44,'#b9183f','#c7a46a')}
  <g fill="#fff" opacity=".7"><circle cx="140" cy="1170" r="68"/><circle cx="650" cy="340" r="52"/></g>
`);

writeBackground('rose', 'rose_ivory_stage', '象牙秀场', `
  ${defs.rose}<rect width="780" height="1688" fill="url(#paper)"/>
  <path d="M0 1120L390 670L780 1120V1688H0Z" fill="#fff"/>
  <path d="M0 1120L390 670L780 1120" fill="none" stroke="#c6a26a" stroke-width="8" opacity=".48"/>
  <g stroke="#b9183f" opacity=".18"><path d="M390 720L0 1688M390 720L130 1688M390 720L260 1688M390 720L390 1688M390 720L520 1688M390 720L650 1688M390 720L780 1688" stroke-width="4"/></g>
  <ellipse cx="390" cy="720" rx="210" ry="90" fill="#c6a26a" opacity=".18" filter="url(#rglow)"/>
  <g transform="translate(390 470)">${roseRings(0,0,.72,36)}</g>
  <rect x="70" y="130" width="640" height="16" fill="#b9183f" opacity=".55"/><rect x="110" y="164" width="560" height="4" fill="#c6a26a" opacity=".65"/>
`);

function cartoonFrame(body, bg = '#fff', radius = 44, border = '#b9183f') {
  return `<defs><filter id="shadow" x="-30%" y="-30%" width="170%" height="180%"><feDropShadow dx="0" dy="9" stdDeviation="7" flood-color="#160d12" flood-opacity=".28"/></filter></defs>
    <rect x="10" y="10" width="236" height="236" rx="${radius}" fill="${bg}" stroke="${border}" stroke-width="10" filter="url(#shadow)"/>${body}`;
}

function ringIcon(color = '#d1aa53') {
  return `<g transform="translate(128 128)" fill="none" stroke="${color}" stroke-linecap="square"><circle r="75" stroke-width="10"/><ellipse rx="78" ry="102" stroke-width="8" transform="rotate(-18)"/><ellipse rx="78" ry="102" stroke-width="8" transform="rotate(24)"/><path d="M0-90V96M-39-18H39M0 28H0" stroke-width="9"/></g>`;
}

function miniMask(primary, secondary, eyes = '#fff') {
  return `<g transform="translate(128 132)"><path d="M0-91Q-88-68-74 25Q-55 86 0 100Q55 86 74 25Q88-68 0-91Z" fill="${primary}" stroke="#090b0f" stroke-width="10"/><path d="M-59-10Q0-38 59-10Q48 55 0 72Q-48 55-59-10Z" fill="${secondary}" stroke="#090b0f" stroke-width="8"/><path d="M-10 2Q-29-21-51-2Q-37 21-11 13ZM10 2Q29-21 51-2Q37 21 11 13Z" fill="${eyes}" stroke="#090b0f" stroke-width="6"/></g>`;
}

function cartoonCute(type = 0, bow = true) {
  return cartoonFrame(cuteFace(128, 142, 1.18, type, bow), ['#fff9fc','#f3edf8','#ecfaff','#fff0f6'][type % 4], 58, ['#ee6a9d','#aa81bd','#76c6e1','#ef7da5'][type % 4]);
}

writeCartoon('eldenRing', 'elden_golden_ring', '金色法环', cartoonFrame(ringIcon(), '#2c281f', 54, '#b7934c'));
writeCartoon('eldenRing', 'elden_great_rune', '大卢恩徽记', cartoonFrame(`<g transform="translate(128 128)" fill="none" stroke="#e3c16d" stroke-width="12"><path d="M0-78V80M-45-18H45M-42 32H42M0-78L-28-108M0-78L28-108" stroke-linecap="square"/><circle cy="-30" r="15" fill="#e3c16d"/></g>`, '#24221c', 54, '#b7934c'));
writeCartoon('eldenRing', 'elden_golden_tree', '小黄金树', cartoonFrame(`<g transform="translate(128 142)" fill="none" stroke="#e0ba62" stroke-linecap="round"><path d="M0 72V-35M0 10L-42-26M0 26L48-14M0 48L-56 8M0 54L62 14" stroke-width="12"/><circle r="68" fill="#d7af59" opacity=".13"/></g>`, '#24231d', 54, '#b7934c'));
writeCartoon('eldenRing', 'elden_little_pot', '小陶罐', cartoonFrame(`<g transform="translate(128 142)"><ellipse rx="60" ry="67" fill="#b97a43" stroke="#291b13" stroke-width="9"/><path d="M-55-35Q0-64 55-35M-57 10Q0 42 57 10" fill="none" stroke="#e2b168" stroke-width="8"/><ellipse cx="-22" cy="0" rx="7" ry="11" fill="#251712"/><ellipse cx="22" cy="0" rx="7" ry="11" fill="#251712"/><path d="M-18 25Q0 37 18 25" fill="none" stroke="#251712" stroke-width="6"/><path d="M-37-62L-25-88M38-62L25-88" stroke="#a56d3f" stroke-width="12"/></g>`, '#33281f', 54, '#b7934c'));
writeCartoon('eldenRing', 'elden_silver_knight', '银铠小骑士', cartoonFrame(`<g transform="translate(128 140)"><circle r="62" fill="#9aa1ad" stroke="#20242d" stroke-width="9"/><path d="M-62-15Q0-52 62-15V5H-62ZM-32 18H-8V38H-32ZM8 18H32V38H8ZM-20 52H20" fill="#20242d"/><path d="M-68-38Q0-106 68-38" fill="none" stroke="#d4b05c" stroke-width="12"/></g>`, '#171c27', 54, '#b7934c'));
writeCartoon('eldenRing', 'elden_moon_scholar', '月光学者', cartoonFrame(`<g transform="translate(128 138)"><circle r="60" fill="#b7a8d9" stroke="#29253d" stroke-width="9"/><path d="M-74-40Q0-112 74-40Z" fill="#373052" stroke="#171423" stroke-width="9"/><ellipse cx="-21" cy="0" rx="7" ry="11" fill="#211d2f"/><ellipse cx="21" cy="0" rx="7" ry="11" fill="#211d2f"/><circle cx="52" cy="-58" r="23" fill="#dfd7ff"/><circle cx="60" cy="-65" r="20" fill="#2b2940"/></g>`, '#1a2038', 54, '#8978c8'));

writeCartoon('spiderverse', 'spider_blue_red', '蓝红 Q 版面罩', cartoonFrame(miniMask('#1768d5','#eb2f64'), '#e7f4ff', 28, '#090b0f'));
writeCartoon('spiderverse', 'spider_white_pink', '白红 Q 版面罩', cartoonFrame(miniMask('#fff','#eb2f64','#eb2f64'), '#fff3f8', 28, '#090b0f'));
writeCartoon('spiderverse', 'spider_black_white', '黑白 Q 版面罩', cartoonFrame(miniMask('#20242d','#f4f6fa'), '#fff', 28, '#090b0f'));
writeCartoon('spiderverse', 'spider_purple_cyan', '紫青 Q 版面罩', cartoonFrame(miniMask('#473a78','#52d9ee'), '#eefcff', 28, '#090b0f'));
writeCartoon('spiderverse', 'spider_hood_gold', '兜帽英雄徽章', cartoonFrame(`<g transform="translate(128 140)"><path d="M0-78Q-72-56-60 24Q-45 72 0 82Q45 72 60 24Q72-56 0-78Z" fill="#5c3b99" stroke="#090b0f" stroke-width="9"/><path d="M-50-9Q0-36 50-9Q40 48 0 63Q-40 48-50-9Z" fill="#f4f6fa" stroke="#090b0f" stroke-width="7"/><path d="M-9 2Q-27-18-46-1Q-34 19-10 12ZM9 2Q27-18 46-1Q34 19 10 12Z" fill="#ffcf35" stroke="#090b0f" stroke-width="5"/></g>`, '#f7e8ff', 28, '#090b0f'));
writeCartoon('spiderverse', 'spider_bot', '蛛网小机器人', cartoonFrame(`<g transform="translate(128 140)"><ellipse rx="66" ry="54" fill="#36d6e7" stroke="#090b0f" stroke-width="9"/><circle cx="-25" r="14" fill="#fff" stroke="#090b0f" stroke-width="6"/><circle cx="25" r="14" fill="#fff" stroke="#090b0f" stroke-width="6"/><circle cx="-25" r="5" fill="#eb2f64"/><circle cx="25" r="5" fill="#eb2f64"/><g stroke="#090b0f" stroke-width="8"><path d="M-52-15L-86-45M52-15L86-45M-56 17L-92 38M56 17L92 38"/></g></g>`, '#fff5da', 28, '#090b0f'));

writeCartoon('sanrio', 'sanrio_white_bow', '蝴蝶结白猫', cartoonCute(0, true));
writeCartoon('sanrio', 'sanrio_black_hood', '尖耳小帽兜', cartoonCute(1, true));
writeCartoon('sanrio', 'sanrio_cloud_ears', '云朵大耳', cartoonCute(2, false));
writeCartoon('sanrio', 'sanrio_pink_ribbon', '粉兔蝴蝶结', cartoonCute(3, true));
writeCartoon('sanrio', 'sanrio_bow_only', '大蝴蝶结', cartoonFrame(`<g transform="translate(128 132)" filter="url(#shadow)"><path d="M0 0C-92-88-155-18 0 30ZM0 0C92-88 155-18 0 30Z" fill="#ee6099" stroke="#9c3f65" stroke-width="9"/><circle cy="15" r="23" fill="#f282ad" stroke="#9c3f65" stroke-width="9"/><path d="M-18 36L-38 83L-4 68L20 92L31 42M18 36L40 79L17 66L2 95L-14 48" fill="#f07aa8" stroke="#9c3f65" stroke-width="8"/></g>`, '#fff0f8', 58, '#ed75a4'));
writeCartoon('sanrio', 'sanrio_strawberry', '草莓小天使', cartoonFrame(`<g transform="translate(128 139)"><path d="M-62-46Q0-100 62-46Q74 46 0 94Q-74 46-62-46Z" fill="#ee4d5c" stroke="#922a39" stroke-width="9"/><path d="M0-72L-35-103L-10-96L5-125L22-96L49-103L24-70Z" fill="#56a951" stroke="#285625" stroke-width="7"/><ellipse cx="-22" cy="-5" rx="7" ry="11" fill="#fff"/><ellipse cx="22" cy="-5" rx="7" ry="11" fill="#fff"/><ellipse cx="-22" cy="-4" rx="3.5" ry="6" fill="#3c2429"/><ellipse cx="22" cy="-4" rx="3.5" ry="6" fill="#3c2429"/><path d="M-16 24Q0 37 16 24" fill="none" stroke="#76222f" stroke-width="6"/><g fill="#ffe7a3"><circle cx="-34" cy="32" r="4"/><circle cx="31" cy="36" r="4"/><circle cx="0" cy="58" r="4"/></g></g>`, '#fff5e8', 58, '#eb6b90'));

writeCartoon('minecraft', 'minecraft_enderman', '方块末影人', cartoonFrame(enderman(104, 25, 1.1), '#dde8f4', 20, '#2b2721'));
writeCartoon('minecraft', 'minecraft_dragon', '方块末影龙', cartoonFrame(blockDragon(43, 85, .9), '#dce7f5', 20, '#2b2721'));
writeCartoon('minecraft', 'minecraft_slime', '方块小史莱姆', cartoonFrame(`<g transform="translate(50 63)"><rect width="156" height="132" rx="9" fill="#6acb4d" stroke="#2b5c24" stroke-width="10"/><rect x="8" y="8" width="28" height="18" fill="#a2ec81"/><rect x="43" y="50" width="19" height="27" fill="#173b16"/><rect x="98" y="50" width="19" height="27" fill="#173b16"/><rect x="70" y="82" width="33" height="14" fill="#173b16"/></g>`, '#e8f7df', 22, '#2b2721'));
writeCartoon('minecraft', 'minecraft_bee', '方块小蜜蜂', cartoonFrame(`<g transform="translate(128 144)"><rect x="-78" y="-48" width="124" height="84" rx="14" fill="#ffd143" stroke="#2b2721" stroke-width="10"/><rect x="-36" y="-46" width="27" height="80" fill="#4a351e"/><rect x="20" y="-46" width="25" height="80" fill="#4a351e"/><rect x="48" y="-24" width="54" height="48" rx="8" fill="#ffd143" stroke="#2b2721" stroke-width="10"/><rect x="64" y="-9" width="13" height="17" fill="#1c1714"/><path d="M-35-48Q-72-104-17-113Q16-105-12-48M5-48Q41-104 75-91Q92-71 35-48" fill="#f6fbff" opacity=".75" stroke="#2b2721" stroke-width="7"/></g>`, '#dff5ff', 22, '#2b2721'));
writeCartoon('minecraft', 'minecraft_diamond', '附魔钻石', cartoonFrame(`<g transform="translate(128 138)"><path d="M0-83L72-38L55 64L0 92L-55 64L-72-38Z" fill="#55dbea" stroke="#173e48" stroke-width="10"/><path d="M0-83L0 92M-72-38H72M-37-38L0-83L37-38M-55 64L-26 5M55 64L26 5" fill="none" stroke="#bff8ff" stroke-width="8"/><circle r="88" fill="#7e58c9" opacity=".2"/></g>`, '#eaebff', 22, '#2b2721'));
writeCartoon('minecraft', 'minecraft_pickaxe', '附魔小镐', cartoonFrame(`<g transform="translate(128 136) rotate(-12)"><path d="M-65 78L45-40" stroke="#725033" stroke-width="19"/><path d="M-3-78Q62-81 91-10Q59-36 14-34Q-22-30-57-2Q-42-60-3-78Z" fill="#55dbea" stroke="#223943" stroke-width="10"/><circle r="96" fill="#8059c7" opacity=".18"/></g>`, '#f4e8c3', 22, '#2b2721'));

function roseCartoon(kind) {
  if (kind === 0) return `<g transform="translate(128 128)" fill="none"><circle r="82" stroke="#b9183f" stroke-width="10"/><circle r="57" stroke="#c7a46a" stroke-width="7" stroke-dasharray="150 42"/><path d="M-40 58L65-44M-65 28L26-65" stroke="#d63860" stroke-width="7"/></g>`;
  if (kind === 1) return `<g transform="translate(128 132)"><path d="M0-82C-65-50-67 53 0 90C67 53 65-50 0-82Z" fill="#e55676" opacity=".22" stroke="#b9183f" stroke-width="8"/><path d="M0-61C-40-38-42 39 0 69C42 39 40-38 0-61Z" fill="none" stroke="#c7a46a" stroke-width="9"/></g>`;
  if (kind === 2) return `<g transform="translate(128 132)"><path d="M0 0C-72-69-122-14 0 25ZM0 0C72-69 122-14 0 25Z" fill="#b9183f" stroke="#6e1028" stroke-width="8"/><circle cy="12" r="19" fill="#d63960" stroke="#6e1028" stroke-width="8"/></g>`;
  if (kind === 3) return `<g transform="translate(128 132)"><rect x="-43" y="-66" width="86" height="124" rx="18" fill="#fff" stroke="#b9183f" stroke-width="9"/><rect x="-25" y="-90" width="50" height="28" rx="6" fill="#c7a46a" stroke="#7a5a28" stroke-width="8"/><rect x="-25" y="-25" width="50" height="54" rx="9" fill="#f6cad6"/><circle cy="-2" r="10" fill="#b9183f"/></g>`;
  if (kind === 4) return `<g transform="translate(128 143)"><path d="M-67 28L-54-34L-22-10L0-60L22-10L54-34L67 28Z" fill="#d4ad57" stroke="#715321" stroke-width="9"/><rect x="-61" y="23" width="122" height="25" rx="7" fill="#b9183f" stroke="#6e1028" stroke-width="8"/></g>`;
  return `<g transform="translate(128 130)"><rect x="-70" y="-45" width="140" height="94" rx="8" fill="#fff" stroke="#b9183f" stroke-width="9"/><path d="M-70-44L0 24L70-44M-70 48L-26 3M70 48L26 3" fill="none" stroke="#c7a46a" stroke-width="9"/><circle cy="2" r="13" fill="#b9183f"/></g>`;
}

['rose_ring','rose_crystal','rose_bow','rose_perfume','rose_crown','rose_envelope'].forEach((id, index) => {
  const labels = ['玫瑰金属环','水晶玫瑰','绯红蝴蝶结','香水瓶','金色皇冠','高定请柬'];
  writeCartoon('rose', id, labels[index], cartoonFrame(roseCartoon(index), ['#fff8fa','#fff4f7','#fff6f8','#fffaf8','#fff7ef','#fff9f8'][index], 44, '#b9183f'));
});

const overwatchRoot = path.join(library, 'overwatch');
const overwatchBackgrounds = [
  ['ow_purple_pose.jpg', '紫焰降临'],
  ['ow_purple_action.jpg', '紫焰激战'],
  ['ow_green_pose.jpg', '翠能降临'],
  ['ow_green_action.jpg', '翠能激战'],
  ['ow_hammer_pose.jpg', '巨盾冲锋'],
  ['ow_hammer_action.jpg', '烈焰战场'],
  ['ow_wraith_pose.jpg', '死神高光'],
  ['ow_wraith_action.jpg', '暗影收割'],
];
const overwatchCartoons = [
  ['ow_ramattra_void.jpg', '虚空拉玛刹'],
  ['ow_ramattra_guardian.jpg', '守护者拉玛刹'],
  ['ow_reinhardt.jpg', '莱因哈特'],
  ['ow_reaper.jpg', '死神'],
  ['ow_tracer.jpg', '猎空'],
  ['ow_mei.jpg', '美'],
  ['ow_moira.jpg', '莫伊拉'],
  ['ow_mech_pilot.jpg', '机甲驾驶员'],
];
if (fs.existsSync(overwatchRoot)) {
  manifest.overwatch = { label: '本地游戏高光素材', backgrounds: [], cartoons: [], audio: [] };
  for (const [file, label] of overwatchBackgrounds) {
    const relative = `asset_library/overwatch/backgrounds/${file}`;
    if (fs.existsSync(path.join(root, 'preview', relative))) {
      manifest.overwatch.backgrounds.push({ id: path.parse(file).name, label, path: relative });
    }
  }
  for (const [file, label] of overwatchCartoons) {
    const relative = `asset_library/overwatch/cartoons/${file}`;
    if (fs.existsSync(path.join(root, 'preview', relative))) {
      manifest.overwatch.cartoons.push({ id: path.parse(file).name, label, path: relative });
    }
  }
  const soundManifest = path.join(overwatchRoot, 'audio', 'manifest.json');
  if (fs.existsSync(soundManifest)) {
    const soundData = JSON.parse(fs.readFileSync(soundManifest, 'utf8'));
    manifest.overwatch.audio = Object.entries(soundData.effects).map(([effect, item]) => ({
      effect,
      description: item.description,
      path: item.path,
      duration: item.duration,
    }));
  }
}

const recordedRoot = path.join(library, 'recorded');
const recordedManifest = path.join(recordedRoot, 'manifest.json');
if (fs.existsSync(recordedManifest)) {
  const recorded = JSON.parse(fs.readFileSync(recordedManifest, 'utf8'));
  manifest.recorded = {
    label: recorded.label || '本次本机实录素材',
    backgrounds: recorded.backgrounds || [],
    cartoons: recorded.cartoons || [],
    audio: recorded.audio || [],
  };
}

fs.writeFileSync(path.join(library, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n', 'utf8');
fs.writeFileSync(
  path.join(library, 'manifest.js'),
  `window.PREVIEW_ASSET_LIBRARY = ${JSON.stringify(manifest, null, 2)};\n`,
  'utf8',
);
console.log(`Generated ${Object.values(manifest.backgrounds).flat().length} backgrounds and ${Object.values(manifest.cartoons).flat().length} cartoons`);
