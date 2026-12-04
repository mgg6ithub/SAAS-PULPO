// Entrada del pulpo (icono mejorado, Logo/Muestras/nuevo icono mejorado.svg) en HTML/SVG, para la landing y la app web.
// Aparece entero y en grande (0-0,35 s) y parpadea (0,55-0,8 s); a 1,2 s quien lo usa lo lleva al logo de la barra.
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
</defs>
        <g id="ep-todo">
          <use href="#ep-arte"/>
          <use href="#ep-brillo"/>
          <g id="ep-ojos"><circle cx="503.5" cy="493.7" r="47.5" fill="#fff"/>
<circle cx="701.4" cy="493.7" r="47.5" fill="#fff"/></g>
        </g>
      </svg>`;

const suave = (x) => (x <= 0 ? 0 : x >= 1 ? 1 : x * x * (3 - 2 * x));
  const tramo = (t, a, dur) => Math.min(1, Math.max(0, (t - a) / dur));

  function dibujar(q, t) {
    // 1. Aparece entero, en grande (fundido y un leve crecimiento).
    const e = suave(tramo(t, 0, 350));
    q("todo").setAttribute("opacity", e);
    q("todo").setAttribute("transform", `translate(594 630) scale(${0.92 + 0.08 * e}) translate(-594 -630)`);
    // 2. Parpadea.
    const p = tramo(t, 550, 240), ojo = 1 - 0.9 * Math.sin(Math.PI * p);
    q("ojos").setAttribute("transform", `translate(0 493.7) scale(1 ${ojo}) translate(0 -493.7)`);
  }

  window.pulpoEntrada = (contenedor) => {
    contenedor.innerHTML = SVG;
    const svg = contenedor.querySelector("svg");
    const q = (id) => contenedor.querySelector("#ep-" + id);
    dibujar(q, 0);
    return { svg, dibujar: (t) => dibujar(q, t) };
  };
})();
