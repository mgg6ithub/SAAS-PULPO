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

// Entrada: el pulpo (icono mejorado, SVG por capas) cae y rebota, saca los tentáculos, le cruza un brillo,
// guiña y vuela a su sitio en la barra. Misma coreografía que la composición de HyperFrames (Logo/animacion).
// Un clic, una tecla o la rueda la saltan. Sin movimiento reducido no se monta (html.intro lo pone el <head>).
(() => {
  const root = document.documentElement;
  const capa = document.getElementById("intro-pulpo");
  if (!capa || !root.classList.contains("intro")) return;
  const svg = capa.querySelector("svg");
  const cuerpo = capa.querySelector(".intro-pulpo__cuerpo");
  const salen = capa.querySelector(".intro-pulpo__salen");
  const luz = capa.querySelector(".intro-pulpo__luz");
  const reflejo = capa.querySelector(".intro-pulpo__reflejo");
  const ojos = capa.querySelectorAll(".intro-pulpo__ojos circle");
  const destino = document.querySelector(".nav .brand img");
  const anims = [];
  const a = (el, kf, op) => { const x = el.animate(kf, { fill: "both", ...op }); anims.push(x); return x; };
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

  // 1. Cae y rebota (estira y aplasta); al salir los tentáculos da un segundo botecito de gelatina.
  a(cuerpo, [
    { opacity: 0, transform: "translateY(-120px) scale(.7, .9)" },
    { opacity: 1, transform: "translateY(0) scale(1.1, .88)", offset: 0.3 },
    { transform: "translateY(-12px) scale(.96, 1.05)", offset: 0.45 },
    { transform: "none", offset: 0.6 },
    { transform: "scale(1.04, .96)", offset: 0.8 },
    { opacity: 1, transform: "none" },
  ], { duration: 1250, easing: "ease-out" });

  // 2. Los tentáculos salen desde el cuerpo hacia fuera (la máscara crece con borde suave).
  a(salen, [{ transform: "scale(.05)" }, { transform: "scale(1)" }],
    { duration: 800, delay: 380, easing: "cubic-bezier(.2,.8,.2,1)" });

  // 3. El brillo de la cabeza aparece y una franja de luz cruza el pulpo.
  a(reflejo, [{ opacity: 0, transform: "scale(.6)" }, { opacity: 1, transform: "none" }],
    { duration: 380, delay: 900, easing: "cubic-bezier(.34,1.56,.64,1)" });
  a(luz, [{ transform: "translateX(0)" }, { transform: "translateX(1700px)" }],
    { duration: 700, delay: 1000, easing: "cubic-bezier(.45,0,.25,1)" });

  // 4. Parpadeo.
  ojos.forEach((o) => a(o, [
    { transform: "scaleY(1)" }, { transform: "scaleY(.1)", offset: 0.5 }, { transform: "scaleY(1)" },
  ], { duration: 220, delay: 1550, easing: "ease-in-out" }));

  // 5. Vuela a la barra (mismo SVG y mismo viewBox que el logo de arriba) y la capa se desvanece.
  setTimeout(() => {
    if (fin) return;
    const de = svg.getBoundingClientRect();
    const a2 = destino ? destino.getBoundingClientRect() : { left: 24, top: 20, width: 34, height: 34 };
    const s = a2.width / de.width;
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
