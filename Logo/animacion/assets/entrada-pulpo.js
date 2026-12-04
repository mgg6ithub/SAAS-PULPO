// Entrada del pulpo (icono mejorado, Logo/Muestras/nuevo icono mejorado.svg) en HTML/SVG, para la landing y la app web.
// Primero la cabeza cae y rebota (0-0,7 s); desde 0,52 s los tentáculos salen uno a uno de dentro hacia fuera y se doblan
// con una onda, como en el agua; parpadeo a 1,45 s; en 1,95 s queda el icono entero en reposo. Sin destellos. El vuelo al logo de la barra lo hace quien lo usa.
// Uso: const p = pulpoEntrada(contenedor); p.dibujar(ms) en cada fotograma; p.svg es el <svg> (mismo encuadre que el icono).
// La misma copia en app/web/, landing/assets/ y Logo/animacion/assets/ (composición HyperFrames): si se cambia una, copiar a las otras.
(() => {
  const SVG = `<svg viewBox="34 70 1120 1120">
        <defs>

 <path id="ep-outline" d="M 584.02 92.08 C 468.86 97.19 356.69 165.53 303.11 266.39 C 254.33 358.19 254.10 476.94 312.49 568.58 C 328.77 594.13 349.61 617.57 315.51 618.88 C 298.99 619.52 269.58 614.96 262.90 607.31 C 256.70 600.19 270.16 590.41 277.88 579.20 C 294.04 555.71 284.97 525.95 263.95 511.32 C 244.47 497.75 214.72 497.17 189.29 505.10 C 133.49 522.49 98.48 580.80 101.10 636.09 C 103.70 690.67 142.98 742.32 193.18 763.42 C 205.93 768.78 219.39 772.17 234.97 774.81 C 249.96 777.35 266.91 779.20 267.16 782.63 C 267.42 786.05 251.01 791.05 236.99 796.74 C 223.16 802.35 211.64 808.64 201.11 816.45 C 157.10 849.13 130.22 908.56 137.79 963.17 C 145.22 1016.72 185.76 1065.64 238.60 1081.44 C 290.37 1096.91 353.94 1080.59 380.28 1034.17 C 394.27 1009.50 397.74 976.33 377.77 954.84 C 367.76 944.08 351.88 936.24 354.87 932.58 C 357.38 929.51 373.13 929.37 387.88 927.19 C 420.08 922.41 447.48 907.86 453.52 914.78 C 459.76 921.92 443.21 951.96 435.90 981.00 C 421.24 1039.31 443.86 1093.60 484.76 1128.69 C 525.12 1163.31 583.28 1179.23 633.73 1161.27 C 687.43 1142.15 732.38 1084.65 715.30 1030.24 C 707.03 1003.90 684.22 978.29 657.06 976.74 C 650.76 976.38 644.22 977.31 642.79 976.08 C 640.85 974.41 648.39 968.72 655.18 961.69 C 665.82 950.67 674.59 936.37 684.81 927.64 C 705.70 909.79 732.63 915.20 760.26 922.92 C 767.07 924.82 773.92 926.86 782.20 928.12 C 790.44 929.36 800.10 929.83 804.55 931.07 C 812.52 933.30 803.76 938.02 795.79 945.30 C 777.94 961.61 764.05 990.78 768.36 1017.31 C 772.75 1044.36 796.05 1068.66 821.60 1082.70 C 920.69 1137.18 1053.59 1037.50 1039.01 928.30 C 1035.37 900.97 1022.49 873.05 1006.42 851.06 C 988.11 826.01 965.67 808.67 935.63 795.58 C 921.90 789.60 906.59 784.51 908.99 781.67 C 910.98 779.30 925.32 778.49 938.73 776.85 C 969.28 773.10 995.06 764.97 1017.09 750.50 C 1064.16 719.60 1094.15 659.81 1084.65 603.48 C 1075.40 548.64 1028.71 497.08 968.82 500.21 C 939.55 501.75 907.13 516.34 905.48 538.99 C 903.82 561.91 933.68 593.08 920.20 608.58 C 907.59 623.07 857.06 623.86 852.24 609.23 C 849.22 600.08 864.10 584.89 875.15 570.53 C 884.21 558.75 890.69 547.52 896.29 535.84 C 941.47 441.64 929.23 318.44 869.02 230.60 C 807.02 140.15 694.15 87.20 584.02 92.08 Z"/>
 <clipPath id="ep-silhouette"><use xlink:href="#ep-outline"/></clipPath>
 <linearGradient id="ep-body" gradientUnits="userSpaceOnUse" x1="450" y1="105" x2="700" y2="685">
  <stop stop-color="#d6a5f7"/><stop offset=".22" stop-color="#b87cf2"/><stop offset=".51" stop-color="#a052ef"/><stop offset=".78" stop-color="#8d3ce9"/><stop offset="1" stop-color="#8436df"/>
 </linearGradient>
 <linearGradient id="ep-middle" gradientUnits="userSpaceOnUse" x1="490" y1="810" x2="680" y2="1140">
  <stop stop-color="#6420ca"/><stop offset=".40" stop-color="#762bd8"/><stop offset=".71" stop-color="#8538e6"/><stop offset="1" stop-color="#6826c7"/>
 </linearGradient>
 <radialGradient id="ep-middleShine" gradientUnits="userSpaceOnUse" cx="668" cy="975" r="145" gradientTransform="translate(0 120) scale(1 .88)">
  <stop stop-color="#c183f4" stop-opacity=".87"/><stop offset=".52" stop-color="#9c50ed" stop-opacity=".35"/><stop offset="1" stop-color="#a05bec" stop-opacity="0"/>
 </radialGradient>
 <linearGradient id="ep-leftLower" gradientUnits="userSpaceOnUse" x1="265" y1="768" x2="382" y2="1035">
  <stop stop-color="#c993f6"/><stop offset=".30" stop-color="#ac68ef"/><stop offset=".62" stop-color="#863cde"/><stop offset="1" stop-color="#6625c9"/>
 </linearGradient>
 <linearGradient id="ep-rightLower" gradientUnits="userSpaceOnUse" x1="906" y1="769" x2="804" y2="1050">
  <stop stop-color="#c990f6"/><stop offset=".31" stop-color="#ae6cef"/><stop offset=".65" stop-color="#873dde"/><stop offset="1" stop-color="#6727c9"/>
 </linearGradient>
 <radialGradient id="ep-join" gradientUnits="userSpaceOnUse" cx="594" cy="603" r="247" gradientTransform="translate(0 50) scale(1 .92)">
  <stop stop-color="#8c3ce7"/><stop offset=".48" stop-color="#9345eb"/><stop offset="1" stop-color="#9345eb" stop-opacity="0"/>
 </radialGradient>
 <linearGradient id="ep-leftArm" gradientUnits="userSpaceOnUse" x1="215" y1="500" x2="283" y2="781">
  <stop stop-color="#d49af7"/><stop offset=".35" stop-color="#ae6aef"/><stop offset=".69" stop-color="#923fe6"/><stop offset="1" stop-color="#7629d6"/>
 </linearGradient>
 <linearGradient id="ep-rightArm" gradientUnits="userSpaceOnUse" x1="957" y1="500" x2="896" y2="780">
  <stop stop-color="#d49af7"/><stop offset=".34" stop-color="#ab67ee"/><stop offset=".73" stop-color="#8739df"/><stop offset="1" stop-color="#7028d0"/>
 </linearGradient>
 <linearGradient id="ep-armFadeL" gradientUnits="userSpaceOnUse" x1="318" y1="660" x2="454" y2="635"><stop stop-color="white"/><stop offset="1" stop-color="black"/></linearGradient>
 <linearGradient id="ep-armFadeR" gradientUnits="userSpaceOnUse" x1="872" y1="660" x2="735" y2="635"><stop stop-color="white"/><stop offset="1" stop-color="black"/></linearGradient>
 <mask id="ep-fadeL" maskUnits="userSpaceOnUse" x="0" y="350" width="560" height="560" style="mask-type:luminance"><rect x="0" y="350" width="560" height="560" fill="url(#ep-armFadeL)"/></mask>
 <mask id="ep-fadeR" maskUnits="userSpaceOnUse" x="640" y="350" width="560" height="560" style="mask-type:luminance"><rect x="640" y="350" width="560" height="560" fill="url(#ep-armFadeR)"/></mask>
 <radialGradient id="ep-curlShadowL" gradientUnits="userSpaceOnUse" cx="327" cy="968" r="50"><stop stop-color="#5e21bf" stop-opacity=".33"/><stop offset="1" stop-color="#5e21bf" stop-opacity="0"/></radialGradient>
 <radialGradient id="ep-curlShadowR" gradientUnits="userSpaceOnUse" cx="845" cy="971" r="51"><stop stop-color="#5e21bf" stop-opacity=".4"/><stop offset="1" stop-color="#5e21bf" stop-opacity="0"/></radialGradient>
 <linearGradient id="ep-gloss" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#f9e9fc"/><stop offset="1" stop-color="#e4c9f8"/></linearGradient>
<linearGradient id="ep-lowerFade" gradientUnits="userSpaceOnUse" x1="0" y1="655" x2="0" y2="755"><stop stop-color="black"/><stop offset="1" stop-color="white"/></linearGradient>
<mask id="ep-lowerMask" maskUnits="userSpaceOnUse" x="0" y="620" width="1200" height="700"><rect x="0" y="620" width="1200" height="700" fill="url(#ep-lowerFade)"/></mask>

<mask id="ep-reg-la" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><polygon points="34,470 594,470 594,690 520,690 470,620 430,661 408,730 347,768 267,784 34,790" fill="#fff" stroke="#fff" stroke-width="30" stroke-linejoin="round" filter="url(#ep-difumina)"/></mask>
<mask id="ep-reg-ra" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><polygon points="1154,470 594,470 594,690 668,690 718,620 758,661 780,730 841,768 907,783 1154,790" fill="#fff" stroke="#fff" stroke-width="30" stroke-linejoin="round" filter="url(#ep-difumina)"/></mask>
<mask id="ep-reg-ll" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><polygon points="34,806 267,800 347,782 408,740 430,661 470,470 540,470 490,760 455,912 415,980 400,1060 380,1190 34,1190" fill="#fff" stroke="#fff" stroke-width="30" stroke-linejoin="round" filter="url(#ep-difumina)"/></mask>
<mask id="ep-reg-rl" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><polygon points="1154,806 907,799 841,782 780,740 758,661 718,470 648,470 700,760 690,925 745,1000 760,1060 770,1190 1154,1190" fill="#fff" stroke="#fff" stroke-width="30" stroke-linejoin="round" filter="url(#ep-difumina)"/></mask>
<mask id="ep-reg-md" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><polygon points="440,470 748,470 715,760 690,925 745,1000 760,1060 770,1190 380,1190 400,1060 415,980 455,912 473,760" fill="#fff" stroke="#fff" stroke-width="30" stroke-linejoin="round" filter="url(#ep-difumina)"/></mask>
<mask id="ep-rev-la" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><circle id="ep-c-la" cx="400" cy="620" r="0" fill="url(#ep-sale)"/></mask>
<mask id="ep-rev-ra" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><circle id="ep-c-ra" cx="788" cy="620" r="0" fill="url(#ep-sale)"/></mask>
<mask id="ep-rev-ll" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><circle id="ep-c-ll" cx="470" cy="760" r="0" fill="url(#ep-sale)"/></mask>
<mask id="ep-rev-rl" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><circle id="ep-c-rl" cx="718" cy="760" r="0" fill="url(#ep-sale)"/></mask>
<mask id="ep-rev-md" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><circle id="ep-c-md" cx="594" cy="780" r="0" fill="url(#ep-sale)"/></mask>
<filter id="ep-difumina" x="-10%" y="-10%" width="120%" height="120%"><feGaussianBlur stdDeviation="6"/></filter>
<radialGradient id="ep-sale"><stop offset=".8" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>
<linearGradient id="ep-bajaCabeza" gradientUnits="userSpaceOnUse" x1="0" y1="540" x2="0" y2="770"><stop stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
<mask id="ep-cabeza" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><ellipse cx="594" cy="420" rx="345" ry="335" fill="url(#ep-bajaCabeza)"/></mask>

<g id="ep-arte"><g clip-path="url(#ep-silhouette)">
 <rect x="90" y="85" width="1010" height="1095" fill="url(#ep-body)"/>
 <path d="M 590,695 C 625,752 697,810 743,875 C 719,908 654,951 629,985 C 643,977 660,973 680,986 C 709,1002 725,1031 719,1069 C 710,1126 656,1168 586,1173 C 510,1174 432,1127 431,1030 C 426,972 448,928 478,890 C 524,830 566,781 590,695 Z" fill="url(#ep-middle)"/>
 <path d="M 590,695 C 625,752 697,810 743,875 C 719,908 654,951 629,985 C 643,977 660,973 680,986 C 709,1002 725,1031 719,1069 C 710,1126 656,1168 586,1173 C 510,1174 432,1127 431,1030 C 426,972 448,928 478,890 C 524,830 566,781 590,695 Z" fill="url(#ep-middleShine)"/>
 <path d="M 420,661 C 460,654 532,635 589,691 C 607,744 564,841 512,881 C 460,922 404,923 346,937 C 373,942 394,971 394,1002 C 393,1052 342,1087 283,1091 C 202,1091 136,1035 132,956 C 126,884 169,811 278,781 C 347,765 408,730 420,661 Z" fill="url(#ep-leftLower)" mask="url(#ep-lowerMask)"/>
 <path d="M 767,658 C 721,647 655,635 595,690 C 581,746 625,842 678,884 C 722,921 779,924 827,937 C 793,941 766,974 767,1005 C 768,1054 815,1099 876,1101 C 960,1102 1036,1038 1043,953 C 1047,880 1001,811 902,781 C 830,764 779,729 767,658 Z" fill="url(#ep-rightLower)" mask="url(#ep-lowerMask)"/>
 <ellipse cx="327" cy="968" rx="54" ry="51" fill="url(#ep-curlShadowL)"/>
 <ellipse cx="845" cy="971" rx="54" ry="53" fill="url(#ep-curlShadowR)"/>
 <ellipse cx="594" cy="605" rx="251" ry="231" fill="url(#ep-join)"/>
 <path d="M 344,609 C 381,593 424,585 449,607 C 466,628 462,680 443,715 C 414,766 355,782 288,782 C 191,785 104,732 99,646 C 92,565 151,497 220,500 C 270,488 303,518 302,552 C 301,579 284,590 250,596 C 261,615 299,632 344,609 Z" fill="url(#ep-leftArm)" mask="url(#ep-fadeL)"/>
 <path d="M 847,611 C 810,594 768,586 743,608 C 727,628 729,680 749,716 C 779,765 840,783 900,782 C 998,785 1083,733 1088,647 C 1093,565 1039,498 970,500 C 922,488 889,518 890,552 C 890,579 908,590 941,596 C 930,616 891,632 847,611 Z" fill="url(#ep-rightArm)" mask="url(#ep-fadeR)"/>
</g></g>
<g id="ep-brillo">
<path d="M 390,234 C 404,204 458,161 511,148 C 531,142 549,148 554,165 C 561,184 549,195 532,200 C 484,214 453,236 430,260 C 413,276 391,265 388,249 C 387,244 388,239 390,234 Z" fill="url(#ep-gloss)"/>
<circle cx="369.8" cy="302.4" r="22.2" fill="#ecd7fa"/>
</g>
        <radialGradient id="ep-sale-union"><stop offset=".6" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>
<mask id="ep-mascara-union" maskUnits="userSpaceOnUse" x="0" y="0" width="1200" height="1250"><ellipse cx="594" cy="730" rx="300" ry="190" fill="url(#ep-sale-union)"/></mask>
</defs>
        <g id="ep-todo">
          <g id="ep-piezas">
            <g id="ep-union" mask="url(#ep-mascara-union)"><use href="#ep-arte"/></g>
<g id="ep-g-md"><g mask="url(#ep-reg-md)"><g mask="url(#ep-rev-md)"><use href="#ep-arte"/></g></g></g>
<g id="ep-g-ll"><g mask="url(#ep-reg-ll)"><g mask="url(#ep-rev-ll)"><use href="#ep-arte"/></g></g></g>
<g id="ep-g-rl"><g mask="url(#ep-reg-rl)"><g mask="url(#ep-rev-rl)"><use href="#ep-arte"/></g></g></g>
<g id="ep-g-la"><g mask="url(#ep-reg-la)"><g mask="url(#ep-rev-la)"><use href="#ep-arte"/></g></g></g>
<g id="ep-g-ra"><g mask="url(#ep-reg-ra)"><g mask="url(#ep-rev-ra)"><use href="#ep-arte"/></g></g></g>
            <g mask="url(#ep-cabeza)"><use href="#ep-arte"/></g>
          </g>
          <g id="ep-entero" style="display:none"><use href="#ep-arte"/></g>
          <use href="#ep-brillo"/>
          <g id="ep-ojos"><circle cx="503.5" cy="493.7" r="47.5" fill="#fff"/>
<circle cx="701.4" cy="493.7" r="47.5" fill="#fff"/></g>
        </g>
      </svg>`;

// Curva de Bézier cúbica (como Cubic de Flutter) para usar exactamente las mismas curvas que la entrada anterior.
  const bezier = (a, b, c, d) => (x) => {
    if (x <= 0) return 0; if (x >= 1) return 1;
    const f = (t, p, q) => 3 * p * t * (1 - t) ** 2 + 3 * q * t * t * (1 - t) + t ** 3;
    let lo = 0, hi = 1, t = x;
    for (let i = 0; i < 30; i++) { t = (lo + hi) / 2; if (f(t, a, c) < x) lo = t; else hi = t; }
    return f(t, b, d);
  };
  const rebote = bezier(.2, .8, .2, 1), salida = bezier(0, 0, .58, 1), vaiven = bezier(.42, 0, .58, 1);
  const suave = (x) => (x <= 0 ? 0 : x >= 1 ? 1 : x * x * (3 - 2 * x));
  const tramo = (t, a, dur) => Math.min(1, Math.max(0, (t - a) / dur));
  const lerp = (a, b, p) => a + (b - a) * p;
  const fotogramas = (kf, p) => {
    for (let i = 1; i < kf.length; i++) {
      if (p <= kf[i][0] || i === kf.length - 1) {
        const a = kf[i - 1], b = kf[i], q = Math.min(1, Math.max(0, (p - a[0]) / (b[0] - a[0])));
        return a.slice(1).map((v, j) => lerp(v, b[j + 1], q));
      }
    }
  };

  // Tentáculos, de dentro hacia fuera (centro, de abajo, de los lados): base (giro y centro del círculo que los descubre),
  // radio final (= largo), lado y gesto: ritmo f, desfase, fuerza, onda k (cuántas curvas a lo largo) y cierre hacia el cuerpo.
  const tentaculos = [
    { k: "md", x: 594, y: 780, r: 450, lado: -1, f: 7.4, fase: 0.0, amp: 1.0, ko: 4.2, cie: 0.5 },
    { k: "ll", x: 470, y: 760, r: 460, lado: -1, f: 9.0, fase: 2.3, amp: 0.8, ko: 3.6, cie: 0.8 },
    { k: "rl", x: 718, y: 760, r: 460, lado: 1, f: 6.3, fase: 4.1, amp: 1.1, ko: 4.8, cie: 0.85 },
    { k: "la", x: 400, y: 620, r: 420, lado: -1, f: 8.2, fase: 1.2, amp: 0.9, ko: 3.8, cie: 1.1 },
    { k: "ra", x: 788, y: 620, r: 420, lado: 1, f: 6.9, fase: 3.4, amp: 0.85, ko: 4.4, cie: 0.9 },
  ];
  const QUIETO = 1950; // ms: todo en reposo, se muestra el icono entero (igual que assets/pultec.png).

  // Cada tentáculo lleva su copia del dibujo y se dobla como en el agua (igual que la primera entrada): cada punto gira
  // sobre la base tanto más cuanto más lejos está (w), con una onda que va de la base a la punta. Los trazos son M/C/Z
  // absolutos: se guardan sus números y se rehacen en cada fotograma.
  const trocear = (d) => { const p = d.match(/[A-Za-z]|-?\d*\.?\d+/g); return { p, n: p.map(Number) }; };
  function doblar(q, g, t) {
    const ms = t - g.retraso, s = Math.max(0, ms) / 1000, fin = QUIETO - g.retraso - 150;
    const cierre = g.lado * -0.3 * g.cie * (1 - suave(ms / 1150)); // salen abiertos y se cierran hacia el cuerpo
    const amp = 0.17 * g.amp * suave(ms / 220) * (1 - suave((ms - 250) / (fin - 250))); // la onda sube rápido y se apaga
    const largo = 0.55 + 0.45 * rebote(tramo(t, g.retraso, 600)); // se estiran al salir
    const mover = (x, y) => {
      const dx = x - g.x, dy = y - g.y, w = Math.min(1, Math.hypot(dx, dy) / g.r);
      const a = ms <= 0 ? 0 : w * (cierre + amp * Math.sin(s * g.f - w * g.ko + g.fase));
      const c = Math.cos(a) * largo, sn = Math.sin(a) * largo;
      return [g.x + dx * c - dy * sn, g.y + dx * sn + dy * c];
    };
    g.trazos.forEach(({ el, attr, p, n }) => {
      const out = p.slice();
      for (let i = 0, par = []; i < p.length; i++) {
        if (isNaN(n[i])) continue;
        par.push(i);
        if (par.length === 2) { const [x, y] = mover(n[par[0]], n[par[1]]); out[par[0]] = x.toFixed(1); out[par[1]] = y.toFixed(1); par = []; }
      }
      el.setAttribute(attr, out.join(" "));
    });
    g.sombras.forEach(({ el, cx, cy }) => { const [x, y] = mover(cx, cy); el.setAttribute("cx", x); el.setAttribute("cy", y); });
    q("c-" + g.k).setAttribute("r", g.r * 1.15 * rebote(tramo(t, g.retraso, 650)));
  }

  function dibujar(q, t) {
    // 1. Primero la cabeza: cae y rebota (estira y aplasta), con origen abajo en el centro.
    const c = fotogramas([[0, 0, -168, .6, .9], [.55, 1, 0, 1.12, .86], [.8, 1, -20, .95, 1.06], [1, 1, 0, 1, 1]], salida(tramo(t, 0, 700)));
    q("todo").setAttribute("opacity", c[0]);
    q("todo").setAttribute("transform", `translate(594 ${700 + c[1]}) scale(${c[2]} ${c[3]}) translate(-594 -700)`);

    // 2. Después los tentáculos: salen uno a uno de dentro hacia fuera, alternando lados, doblándose con una onda.
    const quieto = t >= QUIETO;
    if (!quieto) q.tentaculos.forEach((g) => doblar(q, g, t));
    q("union").setAttribute("opacity", suave(tramo(t, 700, 300)));
    q("piezas").style.display = quieto ? "none" : "";
    q("entero").style.display = quieto ? "" : "none";

    // 3. Parpadeo.
    const ojo = fotogramas([[0, 1], [.5, .1], [1, 1]], vaiven(tramo(t, 1450, 220)))[0];
    q("ojos").setAttribute("transform", `translate(0 493.7) scale(1 ${ojo}) translate(0 -493.7)`);
  }

  window.pulpoEntrada = (contenedor) => {
    contenedor.innerHTML = SVG;
    const svg = contenedor.querySelector("svg");
    const q = (id) => contenedor.querySelector("#ep-" + id);
    const NS = "http://www.w3.org/2000/svg";
    const defs = svg.querySelector("defs");
    // Una copia del dibujo (y de su silueta) por tentáculo, en lugar del <use>, para poder doblarla.
    q.tentaculos = tentaculos.map((t, n) => {
      const g = { ...t, retraso: 520 + n * 80, trazos: [], sombras: [] };
      const clip = document.createElementNS(NS, "clipPath");
      clip.id = "ep-sil-" + t.k;
      const silueta = q("outline").cloneNode();
      silueta.removeAttribute("id");
      clip.appendChild(silueta);
      defs.appendChild(clip);
      const arte = q("arte").firstElementChild.cloneNode(true);
      arte.setAttribute("clip-path", `url(#${clip.id})`);
      const uso = q("g-" + t.k).querySelector("use");
      uso.replaceWith(arte);
      [silueta, ...arte.querySelectorAll("path")].forEach((el) => g.trazos.push({ el, attr: "d", ...trocear(el.getAttribute("d")) }));
      const poli = q("reg-" + t.k).querySelector("polygon");
      g.trazos.push({ el: poli, attr: "points", ...trocear(poli.getAttribute("points")) });
      arte.querySelectorAll("ellipse").forEach((el) => g.sombras.push({ el, cx: +el.getAttribute("cx"), cy: +el.getAttribute("cy") }));
      return g;
    });
    dibujar(q, 0);
    return { svg, dibujar: (t) => dibujar(q, t) };
  };
})();
