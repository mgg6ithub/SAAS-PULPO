// Pultec · landing. Sin dependencias: tema claro/oscuro, una aparición en la portada, pasos con vídeo fijo,
// líneas del bloque «El problema» y vídeos que se reproducen una vez, solo a la vista (nada en bucle).
// La app se abre con el mismo tema que la landing (acceso y nombre de la empresa incluidos).
const conTema = (url) => {
  const oscuro = (document.documentElement.dataset.theme || "light") === "dark";
  const u = new URL(url);
  u.searchParams.set("tema", oscuro ? "oscuro" : "claro");
  return u.toString();
};

(() => {
  const root = document.documentElement;
  root.classList.add("js");
  const quieto = matchMedia("(prefers-reduced-motion: reduce)").matches;

  // En local, «Probar» y «Entrar» llevan a la app de Pultec en local (python3 tool/vivo.py --industrial, puerto 8000).
  if (["localhost", "127.0.0.1"].includes(location.hostname)) {
    document.querySelectorAll('a[href^="https://app.pultec.io/"]').forEach((a) => {
      a.href = a.href.replace("https://app.pultec.io/", "http://localhost:8000/");
    });
  }

  // Tema: el botón alterna y se recuerda en este navegador
  const oscuroSistema = matchMedia("(prefers-color-scheme: dark)");
  const temaActual = () => root.dataset.theme || (oscuroSistema.matches ? "dark" : "light");
  document.getElementById("tema")?.addEventListener("click", () => {
    const nuevo = temaActual() === "dark" ? "light" : "dark";
    root.dataset.theme = nuevo;
    try { localStorage.setItem("pultec-tema", nuevo); } catch (e) {}
  });

  // Barra con borde al bajar
  const nav = document.getElementById("nav");
  const onScroll = () => nav.classList.toggle("is-scrolled", scrollY > 8);
  addEventListener("scroll", onScroll, { passive: true });
  onScroll();

  // Aparición (una vez)
  const io = new IntersectionObserver((es) => es.forEach((e) => {
    if (e.isIntersecting) { e.target.classList.add("is-in"); io.unobserve(e.target); }
  }), { rootMargin: "0px 0px -8% 0px", threshold: 0.15 });
  document.querySelectorAll(".reveal").forEach((el) => io.observe(el));

  // Vídeos: carga perezosa y solo se reproducen mientras se ven
  const reproducir = (v) => { const p = v.play(); if (p) p.catch(() => {}); };
  const vio = new IntersectionObserver((es) => es.forEach(({ target: v, isIntersecting }) => {
    if (isIntersecting) { if (v.dataset.src && !v.src) v.src = v.dataset.src; if (!quieto) reproducir(v); }
    else if (!v.paused) v.pause();
  }), { threshold: 0.25 });
  document.querySelectorAll(".step__video").forEach((v) => vio.observe(v));

  // Cómo funciona: el paso centrado cambia el vídeo grande (fundido entre dos <video>)
  const pasos = [...document.querySelectorAll(".step")];
  const capas = [...document.querySelectorAll(".stage__video")];
  const barra = document.getElementById("progreso");
  let actual = 0, capa = 0;
  const activar = (i) => {
    if (i === actual || i < 0) return;
    actual = i;
    pasos.forEach((p, j) => p.classList.toggle("is-active", j === i));
    if (barra) barra.style.transform = `scaleX(${(i + 1) / pasos.length})`;
    const sig = capas[1 - capa], viejo = capas[capa];
    sig.src = pasos[i].dataset.video;
    sig.poster = pasos[i].dataset.poster;
    sig.currentTime = 0;
    if (!quieto) reproducir(sig);
    sig.classList.add("is-on");
    viejo.classList.remove("is-on");
    setTimeout(() => viejo.pause(), 480);
    capa = 1 - capa;
  };
  if (capas.length) {
    if (barra) barra.style.transform = `scaleX(${1 / pasos.length})`;
    const pio = new IntersectionObserver((es) => es.forEach((e) => { if (e.isIntersecting) activar(pasos.indexOf(e.target)); }), { rootMargin: "-45% 0px -45% 0px" });
    pasos.forEach((p) => pio.observe(p));
    new IntersectionObserver(([e]) => { const v = capas[capa]; if (e.isIntersecting && !quieto) reproducir(v); else v.pause(); }, { threshold: 0.1 })
      .observe(document.querySelector(".story__stage"));
  }

  // El problema: líneas discontinuas de cada carta a Pultec y de Pultec a cada resultado
  const flujo = document.getElementById("flujo");
  const lineas = flujo?.querySelector(".flow__lines");
  const dibujar = () => {
    if (!flujo || getComputedStyle(lineas).display === "none") return;
    const f = flujo.getBoundingClientRect();
    const c = flujo.querySelector(".flow__core").getBoundingClientRect();
    const cx = c.left - f.left, cy = c.top - f.top + c.height / 2, cr = cx + c.width;
    let d = "";
    flujo.querySelectorAll(".mess").forEach((m) => {
      const r = m.getBoundingClientRect(), x = r.right - f.left, y = r.top - f.top + r.height / 2, k = (cx - x) / 2;
      d += `<path d="M${x} ${y} C${x + k} ${y} ${cx - k} ${cy} ${cx} ${cy}"/>`;
    });
    flujo.querySelectorAll(".flow__out li").forEach((o) => {
      const r = o.getBoundingClientRect(), x = r.left - f.left, y = r.top - f.top + r.height / 2, k = (x - cr) / 2;
      d += `<path class="out" d="M${cr} ${cy} C${cr + k} ${cy} ${x - k} ${y} ${x} ${y}"/>`;
    });
    lineas.innerHTML = d;
  };
  dibujar();
  addEventListener("resize", dibujar);
  document.fonts?.ready.then(dibujar);

  // Facturación mensual / anual y precios con o sin IVA (21 %)
  let k = "Mes", iva = false;
  const euros = (txt) => {
    const n = parseFloat(txt) * (iva ? 1.21 : 1);
    return n.toLocaleString("es-ES", { maximumFractionDigits: 2, minimumFractionDigits: Number.isInteger(n) ? 0 : 2 }) + " €";
  };
  const precios = () => {
    document.querySelectorAll("[data-price-mes]").forEach((p) => { p.textContent = euros(p.dataset["price" + k]); });
    document.querySelectorAll("[data-per-mes]").forEach((p) => { p.textContent = p.dataset["per" + k]; });
    document.querySelectorAll("[data-iva-nota]").forEach((p) => { p.textContent = iva ? "Precios con IVA (21 %)." : "Precios sin IVA."; });
    // Los botones de los planes llevan el periodo elegido a la app (lo usará el paso de pago).
    document.querySelectorAll("[data-plan-pago]").forEach((a) => {
      a.href = a.href.replace(/periodo=\w+/, "periodo=" + (k === "Mes" ? "mensual" : "anual"));
    });
  };
  document.querySelectorAll("[data-billing]").forEach((b) => b.addEventListener("click", () => {
    k = b.dataset.billing === "mes" ? "Mes" : "Anio";
    document.querySelectorAll("[data-billing]").forEach((x) => x.classList.toggle("is-on", x === b));
    precios();
  }));
  document.querySelectorAll("[data-iva]").forEach((b) => b.addEventListener("click", () => {
    iva = b.dataset.iva === "con";
    document.querySelectorAll("[data-iva]").forEach((x) => x.classList.toggle("is-on", x === b));
    precios();
  }));

})();

// «Entrar» y «Probar gratis» llevan a la misma pantalla de acceso de la app (app.pultec.io): ahí se entra, se crea
// la cuenta o se usa Google. Los botones de precios añaden el plan elegido (?plan=…&periodo=…) para el paso de pago.
(() => {
  // Con sesión abierta en la app (cookie `pultec_sesion` que deja app.pultec.io), «Entrar» pasa a «Ir a Pultec» y
  // sobra «Probar gratis» de la barra.
  const conSesion = document.cookie.split("; ").includes("pultec_sesion=1");
  if (conSesion) {
    document.querySelectorAll('#nav [data-acceso="entrar"]').forEach((a) => { a.textContent = "Ir a Pultec"; });
    document.querySelectorAll('#nav [data-acceso="registro"]').forEach((a) => { a.style.display = "none"; });
  }

  document.querySelectorAll("[data-acceso]").forEach((a) => a.addEventListener("click", (e) => {
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.button === 1) return; // abrir en otra pestaña: enlace normal
    e.preventDefault();
    const u = new URL(a.href);
    if (conSesion) u.search = ""; // ya dentro: directo a la app
    location.href = conTema(u.toString());
  }));
})();

// Entrada: el pulpo cae grande en el centro, saca los tentáculos, guiña y vuela a su sitio en la barra.
// Un clic, una tecla o la rueda la saltan. Sin movimiento reducido no se monta (html.intro lo pone el <head>).
(() => {
  const root = document.documentElement;
  const capa = document.getElementById("intro-pulpo");
  if (!capa || !root.classList.contains("intro")) return;
  const svg = capa.querySelector("svg");
  const cabeza = capa.querySelector(".intro-pulpo__cabeza");
  const ojos = capa.querySelectorAll(".intro-pulpo__ojos circle");
  const tentaculos = [...capa.querySelectorAll(".intro-t")];
  const destino = document.querySelector(".nav .brand img");
  const anims = [];
  const a = (el, kf, op) => { const x = el.animate(kf, { fill: "both", ...op }); anims.push(x); return x; };
  const rebote = "cubic-bezier(.34,1.56,.64,1)";
  let fin = false;

  const terminar = () => {
    if (fin) return;
    fin = true;
    root.classList.remove("intro");
    capa.remove();
    ["click", "keydown", "wheel", "touchstart"].forEach((e) => removeEventListener(e, saltar));
  };
  const saltar = () => { anims.forEach((x) => x.finish()); terminar(); };
  ["click", "keydown", "wheel", "touchstart"].forEach((e) => addEventListener(e, saltar, { passive: true }));

  // 1. La cabeza cae y rebota (estira y aplasta).
  a(cabeza, [
    { opacity: 0, transform: "translateY(-120px) scale(.6, .9)" },
    { opacity: 1, transform: "translateY(0) scale(1.12, .86)", offset: 0.55 },
    { transform: "translateY(-14px) scale(.95, 1.06)", offset: 0.8 },
    { opacity: 1, transform: "none" },
  ], { duration: 700, easing: "ease-out" });

  // 2. Los tentáculos salen uno a uno, de dentro hacia fuera, alternando lados. Mientras salen se doblan
  // como en el agua: cada punto gira sobre la base tanto más cuanto más cerca de la punta, con una onda
  // que recorre el tentáculo de la base a la punta; se cierran hacia el cuerpo y se calman hasta su forma.
  const orden = [0, 3, 1, 4, 2, 5];
  // Cada tentáculo con su ritmo, fuerza y desfase, para que no hagan el mismo gesto a la vez.
  const gestos = [
    { f: 7.4, fase: 0.0, amp: 1.0, k: 4.2, cie: 1.0 },
    { f: 9.0, fase: 2.3, amp: 0.65, k: 3.4, cie: 0.6 },
    { f: 6.3, fase: 4.1, amp: 1.15, k: 5.0, cie: 0.85 },
    { f: 8.2, fase: 1.2, amp: 0.8, k: 3.8, cie: 1.15 },
    { f: 6.9, fase: 3.4, amp: 1.05, k: 4.6, cie: 0.7 },
    { f: 8.7, fase: 5.2, amp: 0.7, k: 3.6, cie: 1.05 },
  ];
  const inicio = performance.now();
  const ondas = orden.map((i, n) => {
    const t = tentaculos[i];
    const d0 = t.getAttribute("d");
    const num = d0.match(/-?\d+(\.\d+)?/g).map(Number);
    const pts = [];
    for (let k = 0; k < num.length; k += 2) pts.push([num[k], num[k + 1]]);
    let largo = 0;
    const acum = pts.map((p, k) => (k ? (largo += Math.hypot(p[0] - pts[k - 1][0], p[1] - pts[k - 1][1])) : 0));
    const w = acum.map((x) => x / largo); // 0 en la base, 1 en la punta
    const retraso = 450 + n * 90;
    a(t, [{ strokeDashoffset: 1 }, { strokeDashoffset: 0 }], { duration: 650, delay: retraso, easing: "cubic-bezier(.2,.8,.2,1)" });
    return { t, d0, pts, w, retraso, lado: i < 3 ? -1 : 1, ...gestos[n] };
  });
  const suave = (x) => (x <= 0 ? 0 : x >= 1 ? 1 : x * x * (3 - 2 * x));
  const mover = (ahora) => {
    if (fin) return;
    let vivo = false;
    ondas.forEach(({ t, d0, pts, w, retraso, lado, f, fase, amp: fuerza, k: kOnda, cie }) => {
      const ms = ahora - inicio - retraso;
      const dur = 2000;
      if (ms >= dur) { t.setAttribute("d", d0); return; }
      vivo = true;
      const s = Math.max(0, ms) / 1000;
      const cierre = lado * -0.22 * cie * (1 - suave(ms / 1100)); // abiertos al salir, se cierran hacia el cuerpo
      const amp = 0.12 * fuerza * suave(ms / 250) * (1 - suave((ms - 300) / (dur - 300))); // la onda sube rápido y se apaga
      const [bx, by] = pts[0];
      const q = pts.map(([x, y], k) => {
        const ang = w[k] * (cierre + amp * Math.sin(s * f - w[k] * kOnda + fase));
        const c = Math.cos(ang), sn = Math.sin(ang);
        const dx = x - bx, dy = y - by;
        return [(bx + dx * c - dy * sn).toFixed(1), (by + dx * sn + dy * c).toFixed(1)];
      });
      t.setAttribute("d", `M${q[0]}C${q[1]} ${q[2]} ${q[3]}C${q[4]} ${q[5]} ${q[6]}`);
    });
    if (vivo) requestAnimationFrame(mover);
  };
  requestAnimationFrame(mover);

  // 3. Parpadeo.
  ojos.forEach((o) => a(o, [
    { transform: "scaleY(1)" }, { transform: "scaleY(.1)", offset: 0.5 }, { transform: "scaleY(1)" },
  ], { duration: 220, delay: 1450, easing: "ease-in-out" }));

  // 4. Vuela a la barra (de su tamaño y posición al del logo de arriba) y la capa se desvanece.
  setTimeout(() => {
    if (fin) return;
    const de = svg.getBoundingClientRect();
    const a2 = destino ? destino.getBoundingClientRect() : { left: 24, top: 20, width: 34, height: 34 };
    // El PNG de la barra deja ~8 % de margen: se apunta a su zona útil.
    const util = a2.width * 0.92;
    const s = util / de.width;
    const dx = a2.left + a2.width / 2 - (de.left + de.width / 2);
    const dy = a2.top + a2.height / 2 - (de.top + de.height / 2);
    a(svg, [
      { transform: "none" },
      { transform: `translate(${dx * 0.15}px, ${dy * 0.05 - 20}px) scale(1.05)`, offset: 0.2 },
      { transform: `translate(${dx}px, ${dy}px) scale(${s})` },
    ], { duration: 750, easing: "cubic-bezier(.65,0,.25,1)" });
    a(capa, [{ backgroundColor: getComputedStyle(capa).backgroundColor }, { backgroundColor: "transparent" }],
      { duration: 500, delay: 250, easing: "ease-out" }).finished.then(() => {}, () => {});
    setTimeout(terminar, 760);
  }, 2050);
})();
