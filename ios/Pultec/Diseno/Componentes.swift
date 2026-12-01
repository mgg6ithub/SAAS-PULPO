import SwiftUI

// Piezas reutilizables de Pultec iOS (estilo Andrea Reader). Antes de crear una
// vista nueva, reutiliza estas; si hace falta otra, créala aquí con nombre.
// Reglas: hojas de formulario con X a la izquierda, ✓ a la derecha y título
// centrado; hojas de consulta con X a la derecha; nunca texto en esos botones.
// El color (puntos, insignias, anillos) sustituye al icono: cuantos menos, mejor.

// MARK: Fondo y títulos

struct FondoTema: ViewModifier {
    @Environment(\.paleta) private var paleta

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .background(paleta.degradado.ignoresSafeArea())
    }
}

extension View {
    func fondoTema() -> some View { modifier(FondoTema()) }

    /// Título de pantalla raíz a la izquierda (icono 14 + texto 15 semibold), como Andrea.
    func tituloPantalla(_ titulo: LocalizedStringKey, icono: String) -> some View {
        modifier(TituloPantalla(titulo: Text(titulo), icono: icono))
    }

    /// Hoja con el tema de la app (paleta, colores de texto y acento).
    func conTema(_ paleta: Paleta) -> some View {
        environment(\.paleta, paleta)
            .tint(paleta.acento)
    }
}

struct TituloPantalla: ViewModifier {
    @Environment(\.paleta) private var paleta
    @Environment(AppEstado.self) private var estado
    let titulo: Text
    let icono: String

    func body(content: Content) -> some View {
        content
            .navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if icono == "logo" {
                        // Inicio: el pulpo de Pultec, sin texto. Es donde acaba encajado el de la entrada.
                        LogoPulpo(ancho: 34)
                            .opacity(estado.introActiva ? 0 : 1)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { estado.marcoLogo = $0 }
                    } else {
                        HStack(spacing: 6) {
                            Simbolo(nombre: icono).font(.system(size: 14, weight: .semibold))
                            titulo.font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(paleta.texto)
                        .fixedSize()
                    }
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .toolbarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
    }
}

// MARK: Superficies

struct Tarjeta<Contenido: View>: View {
    @Environment(\.paleta) private var paleta
    var relleno: CGFloat = 16
    @ViewBuilder let contenido: Contenido

    var body: some View {
        contenido
            .padding(relleno)
            .frame(maxWidth: .infinity, alignment: .leading)
            .relieve()
    }
}

/// Encabezado de bloque: título y, opcional, cifra en color.
struct EncabezadoBloque: View {
    let titulo: LocalizedStringKey
    var cifra: Int? = nil
    var color: Color = .secondary

    var body: some View {
        HStack(spacing: 6) {
            Text(titulo).font(.app(.headline, .semibold))
            if let cifra { Text("\(cifra)").font(.app(.headline, .semibold)).foregroundStyle(color) }
            Spacer(minLength: 0)
        }
    }
}

/// Cifra grande del resumen: icono en cuadrado tintado, título, número y subtítulo, barrita de color abajo.
struct TarjetaCifra: View {
    @Environment(\.paleta) private var paleta
    let titulo: LocalizedStringKey
    let valor: Int
    let subtitulo: LocalizedStringKey
    let icono: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icono)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 32, height: 32)
                    .background(color.opacity(0.13), in: .rect(cornerRadius: 9, style: .continuous))
                Text(titulo).font(.app(.subheadline, .medium)).foregroundStyle(.secondary).lineLimit(1)
            }
            Text("\(valor)").font(.system(size: 30, weight: .semibold)).foregroundStyle(valor > 0 && color == .pRojo ? color : paleta.texto)
                .contentTransition(.numericText())
            Text(subtitulo).font(.app(.caption)).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(14)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Canto de color abajo de lado a lado, recortado por la tarjeta (como el borde inferior de la web).
        .overlay(alignment: .bottom) { color.frame(height: 3) }
        .clipShape(.rect(cornerRadius: 16, style: .continuous))
        .relieve()
    }
}

/// Píldora con cifra (Inicio: activos, órdenes, técnicos, incidencias), con relieve.
struct PildoraCifra: View {
    let icono: String
    let valor: Int?
    let texto: LocalizedStringKey
    var color: Color = .secondary

    var body: some View {
        HStack(spacing: 7) {
            Simbolo(nombre: icono)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(color == .secondary ? Color.pMorado : color)
            if let valor { Text("\(valor)").font(.app(.subheadline, .semibold)).foregroundStyle(color == .secondary ? Color.primary : color) }
            Text(texto).font(.app(.subheadline)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(FondoRelieve(forma: Capsule()))
    }
}

/// Selector como las pastillas de la web: punto de color, nombre y cifra; la elegida, en relieve.
struct SelectorPastillas<Valor: Hashable>: View {
    @Binding var seleccion: Valor
    let opciones: [(valor: Valor, texto: LocalizedStringKey, color: Color, cifra: Int?)]
    @Namespace private var marca

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(opciones.enumerated()), id: \.offset) { _, o in
                let elegida = o.valor == seleccion
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { seleccion = o.valor }
                } label: {
                    HStack(spacing: 5) {
                        Punto(color: o.color, tamano: 7)
                        Text(o.texto).font(.app(.footnote, elegida ? .semibold : .regular)).lineLimit(1)
                        if let c = o.cifra { Text("\(c)").font(.app(.footnote)).foregroundStyle(.secondary) }
                    }
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(elegida ? Color.primary : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background {
                        if elegida { FondoRelieve(forma: Capsule()).matchedGeometryEffect(id: "marca", in: marca) }
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: elegida)
            }
        }
        .padding(4)
        .background(Color.gray.opacity(0.1), in: .capsule)
    }
}

// MARK: Color en vez de iconos

struct Punto: View {
    let color: Color
    var tamano: CGFloat = 8
    var body: some View { Circle().fill(color).frame(width: tamano, height: tamano) }
}

/// Píldora con punto (criticidad, estado…).
struct Insignia: View {
    let texto: LocalizedStringKey
    let color: Color
    var punto = true
    var icono: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icono { Image(systemName: icono).font(.system(size: 10, weight: .bold)) }
            else if punto { Punto(color: color, tamano: 6) }
            Text(texto).font(.app(.caption, .medium)).lineLimit(1)
        }
        .foregroundStyle(color == .secondary ? Color.secondary : color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background((color == .secondary ? Color.gray : color).opacity(0.12), in: .capsule)
    }
}

/// Anillo de progreso moderno (ciclo del mantenimiento, estado de la OT): pista suave, arco en degradado angular
/// con punta redondeada y brillo, relleno tenue dentro y, si hace falta, un símbolo pequeño en el centro.
/// Lleno = 30 días o más. Sin color propio, pinta por los días que quedan, igual para todas: 0–3 rojo, 4–10 ámbar.
enum Ciclo {
    static let ventanaDias = 30.0

    /// Lo que queda sobre la ventana común de 30 días (no sobre la frecuencia de cada orden).
    static func valor(dias: Int) -> Double { min(1, max(0, Double(dias) / ventanaDias)) }

    static func color(valor: Double) -> Color {
        let dias = (valor * ventanaDias).rounded()
        return dias <= 3 ? .pRojo : dias <= 10 ? .pAmbar : .pVerde
    }
}

struct AnilloProgreso: View {
    let valor: Double
    var color: Color? = nil
    var simbolo: String? = nil
    var tamano: CGFloat = 26
    var girando = false
    @State private var mostrado = 0.0
    @State private var giro = 0.0

    private var tinta: Color { color ?? Ciclo.color(valor: valor) }

    var body: some View {
        let grosor = tamano * 0.15
        ZStack {
            Circle().fill(tinta.opacity(0.08))
            Circle().stroke(tinta.opacity(0.16), lineWidth: grosor)
            Circle()
                .trim(from: 0, to: max(0.001, mostrado))
                .stroke(AngularGradient(colors: [tinta.opacity(0.45), tinta], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * max(0.001, mostrado))),
                        style: StrokeStyle(lineWidth: grosor, lineCap: .round))
                .rotationEffect(.degrees(-90 + giro))
                .shadow(color: tinta.opacity(0.35), radius: 2.5)
            if let simbolo {
                Image(systemName: simbolo)
                    .font(.system(size: tamano * 0.36, weight: .bold))
                    .foregroundStyle(tinta)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .padding(grosor / 2)
        .frame(width: tamano, height: tamano)
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) { mostrado = valor }
            if girando { withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) { giro = 360 } }
        }
        .onChange(of: valor) { _, v in withAnimation(.spring(response: 0.6, dampingFraction: 0.85)) { mostrado = v } }
        .accessibilityHidden(true)
    }
}

/// El anillo de ciclo de los mantenimientos.
struct AnilloCiclo: View {
    let valor: Double
    var tamano: CGFloat = 26
    var body: some View { AnilloProgreso(valor: valor, tamano: tamano) }
}

/// Estado de la OT en anillo: pendiente = cuánto queda de su ciclo; vencida = rojo con «!»; en curso = azul girando
/// (pausa si está pausada); hecha = verde lleno con ✓; cancelada o interrumpida = rojo con ✕.
struct CirculoEstado: View {
    let ot: OrdenTrabajo
    var tamano: CGFloat = 26

    var body: some View {
        switch ot.estado {
        case .completada:
            AnilloProgreso(valor: 1, color: .pVerde, simbolo: "checkmark", tamano: tamano)
        case .cancelada, .interrumpida:
            AnilloProgreso(valor: 1, color: .pRojo, simbolo: "xmark", tamano: tamano)
        case .enCurso:
            AnilloProgreso(valor: ot.pausada ? 1 : 0.7, color: .pAzul, simbolo: ot.pausada ? "pause.fill" : nil, tamano: tamano,
                           girando: !ot.pausada)
        case .pendiente:
            if ot.vencida {
                AnilloProgreso(valor: 0.06, color: .pRojo, simbolo: "exclamationmark", tamano: tamano)
            } else {
                AnilloProgreso(valor: ciclo, tamano: tamano)
            }
        }
    }

    /// Cuánto queda hasta la fecha, sobre la ventana común de 30 días.
    private var ciclo: Double {
        guard let f = ot.proximo else { return 1 }
        return Ciclo.valor(dias: Fechas.dias(desde: Fechas.hoy, hasta: f))
    }
}

/// Técnico de la OT con chevrons: menú para asignar otro, el más adecuado o quitarlo (como en la web).
struct MenuTecnicoOT: View {
    @Environment(Almacen.self) private var almacen
    let ot: OrdenTrabajo
    var tamano: CGFloat = 24

    var body: some View {
        Menu {
            Button {
                if let w = almacen.masAdecuado(grupo: ot.grupoId) { Task { await almacen.asignar(ot, a: [w.id]) } }
            } label: { Label("El más adecuado", systemImage: "sparkles") }
            Divider()
            ForEach(almacen.tecnicos.filter(\.activo)) { w in
                Button { Task { await almacen.asignar(ot, a: [w.id]) } } label: {
                    Label(w.nombreCompleto, systemImage: ot.tecnicoIds.contains(w.id) ? "checkmark" : "person")
                }
            }
            if !ot.tecnicoIds.isEmpty {
                Divider()
                Button(role: .destructive) { Task { await almacen.asignar(ot, a: []) } } label: {
                    Label("Quitar técnico", systemImage: "person.crop.circle.badge.xmark")
                }
            }
        } label: {
            HStack(spacing: 3) {
                Avatar(tecnico: almacen.tecnico(ot.tecnicoIds.first), tamano: tamano)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text("Técnico: \(almacen.tecnico(ot.tecnicoIds.first)?.nombreCompleto ?? String(localized: "sin asignar"))"))
    }
}

struct Avatar: View {
    let tecnico: Tecnico?
    var tamano: CGFloat = 28
    var conEstado = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if let tecnico {
                    Text(tecnico.iniciales)
                        .font(.system(size: tamano * 0.38, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: tamano, height: tamano)
                        .background(tecnico.colorSwift, in: .circle)
                } else {
                    Image(systemName: "person.crop.circle.badge.questionmark")
                        .font(.system(size: tamano * 0.6))
                        .foregroundStyle(.secondary)
                        .frame(width: tamano, height: tamano)
                }
            }
            if conEstado, let tecnico {
                Punto(color: tecnico.estadoHoy.color, tamano: tamano * 0.3)
                    .overlay(Circle().stroke(Color(uiColor: .systemBackground), lineWidth: 2))
            }
        }
        .accessibilityLabel(Text(tecnico?.nombreCompleto ?? String(localized: "Sin técnico")))
    }
}

/// Icono del activo según su clave (mismas claves que la web: brazo, camion, bomba…). En gris: el activo no tiene criticidad.
struct IconoActivo: View {
    let clave: String
    var tamano: CGFloat = 34

    static let catalogo: [(String, LocalizedStringKey, String)] = [
        ("brazo", "Brazo industrial", "IconoActivos"),
        ("camion", "Camión", "truck.box"),
        ("fabrica", "Máquina industrial", "building.2"),
        ("motor", "Motor", "gearshape"),
        ("compresor", "Compresor", "wind"),
        ("bomba", "Bomba de agua", "drop"),
        ("electrico", "Equipo eléctrico", "bolt"),
        ("herramientas", "Herramientas", "wrench.and.screwdriver"),
        ("mantenimiento", "Equipo de mantenimiento", "hammer"),
        ("tractor", "Tractor", "tractor"),
        ("combustible", "Depósito de combustible", "fuelpump"),
        ("medidor", "Medidor", "gauge.with.dots.needle.33percent"),
    ]

    static func simbolo(_ clave: String) -> String {
        catalogo.first { $0.0 == clave }?.2 ?? "IconoActivos"
    }

    var body: some View {
        Simbolo(nombre: Self.simbolo(clave))
            .font(.system(size: tamano * 0.45, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: tamano, height: tamano)
            .background(Color.gray.opacity(0.12), in: .rect(cornerRadius: tamano * 0.28, style: .continuous))
    }
}

// MARK: Filas

/// Fila de OT para todas las listas (oficina y técnico).
struct FilaOT: View {
    @Environment(Almacen.self) private var almacen
    let ot: OrdenTrabajo
    var mostrarTecnico = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CirculoEstado(ot: ot).padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(ot.nombre).font(.app(.body, .semibold)).lineLimit(1)
                if let a = almacen.activo(ot.activoId) {
                    Text(a.nombreCompleto).font(.app(.subheadline)).foregroundStyle(.secondary).lineLimit(1)
                }
                HStack(spacing: 6) {
                    Insignia(texto: ot.criticidad.corta, color: ot.criticidad.color)
                    if ot.estado == .enCurso {
                        Insignia(texto: ot.pausada ? "Pausada" : "En curso", color: .pAzul)
                    } else if ot.vencida {
                        Insignia(texto: "Vencida", color: .pRojo, icono: "exclamationmark.triangle")
                    }
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                if let p = ot.proximo ?? ot.ultimo {
                    Text(Fechas.corta(p)).font(.app(.caption)).foregroundStyle(.secondary)
                }
                if let f = ot.franja { Text(f).font(.app(.caption2)).foregroundStyle(.tertiary) }
                if mostrarTecnico {
                    if ot.estado.abierta && almacen.tecnicoActivo == nil { MenuTecnicoOT(ot: ot) }
                    else { Avatar(tecnico: almacen.tecnico(ot.tecnicoIds.first), tamano: 24) }
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
    }
}

struct FilaIncidencia: View {
    @Environment(Almacen.self) private var almacen
    let incidencia: Incidencia

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: incidencia.estado.icono)
                .foregroundStyle(incidencia.estado == .abierta ? incidencia.gravedad.color : incidencia.estado.color)
                .font(.system(size: 18))
            VStack(alignment: .leading, spacing: 4) {
                Text(incidencia.descripcion).font(.app(.body, .semibold)).lineLimit(2)
                Text(almacen.activo(incidencia.activoId)?.nombreCompleto ?? "")
                    .font(.app(.subheadline)).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 6) {
                    Insignia(texto: incidencia.gravedad.etiqueta, color: incidencia.gravedad.color)
                    Insignia(texto: incidencia.estado.etiqueta, color: incidencia.estado.color, icono: incidencia.estado.icono)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(Fechas.relativo(incidencia.creada)).font(.app(.caption)).foregroundStyle(.secondary)
                Avatar(tecnico: almacen.tecnico(incidencia.tecnicoId), tamano: 22)
            }
        }
        .padding(.vertical, 2)
        .contentShape(.rect)
    }
}

struct FilaActivo: View {
    @Environment(Almacen.self) private var almacen
    let activo: Activo

    var body: some View {
        let planes = almacen.planesDe(activo.id)
        let proximo = planes.compactMap { almacen.otAbierta(de: $0)?.proximo }.min()
        HStack(spacing: 12) {
            IconoActivo(clave: activo.icono)
            VStack(alignment: .leading, spacing: 3) {
                Text(activo.nombreCompleto).font(.app(.body, .semibold)).lineLimit(1)
                Group {
                    if let proximo {
                        Text("Próximo \(Fechas.corta(proximo))").foregroundStyle(proximo < Fechas.hoy ? Color.pRojo : Color.secondary)
                    } else {
                        Text("Sin mantenimientos").foregroundStyle(.secondary)
                    }
                }
                .font(.app(.subheadline))
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text("\(Int(activo.horasHoy)) h").font(.app(.subheadline, .medium))
                let c = almacen.hijos(activo.id).count
                if c > 0 {
                    Label("\(c)", systemImage: "square.stack.3d.up").font(.app(.caption)).foregroundStyle(.secondary)
                }
            }
        }
        .contentShape(.rect)
    }
}

// MARK: Vacíos, carga y avisos

/// Vacío centrado con icono en círculo, como la web (nunca datos inventados).
struct EstadoVacio: View {
    let icono: String
    let titulo: LocalizedStringKey
    var mensaje: LocalizedStringKey? = nil

    var body: some View {
        VStack(spacing: 12) {
            Simbolo(nombre: icono)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 56, height: 56)
                .background(Color.gray.opacity(0.12), in: .circle)
            Text(titulo).font(.app(.headline)).multilineTextAlignment(.center)
            if let mensaje {
                Text(mensaje).font(.app(.subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

/// Aviso breve abajo («Incidencia enviada»).
struct Toast: View {
    let texto: String
    var error = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: error ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(error ? Color.pRojo : Color.pVerde)
            Text(texto).font(.app(.subheadline, .medium)).foregroundStyle(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.85), in: .capsule)
        .padding(.top, 8)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// Consejo morado con bombilla y X (va en el `header:` de una sección, nunca como fila).
struct Consejo: View {
    let texto: LocalizedStringKey
    let clave: String
    @AppStorage private var cerrado: Bool

    init(_ texto: LocalizedStringKey, clave: String) {
        self.texto = texto
        self.clave = clave
        _cerrado = AppStorage(wrappedValue: false, "consejo.\(clave)")
    }

    var body: some View {
        if !cerrado {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lightbulb").foregroundStyle(Color.pMorado)
                Text(texto).font(.app(.footnote)).foregroundStyle(Color.pMorado).frame(maxWidth: .infinity, alignment: .leading)
                Button { withAnimation { cerrado = true } } label: { Image(systemName: "xmark").font(.caption.bold()) }
                    .buttonStyle(.plain).foregroundStyle(Color.pMorado)
                    .accessibilityLabel(Text("Cerrar consejo"))
            }
            .padding(12)
            .background(Color.pMorado.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
            .textCase(nil)
        }
    }
}

// MARK: Botones de hoja

/// Cerrar una hoja: X, nunca texto.
struct BotonCerrar: View {
    @Environment(\.dismiss) private var dismiss
    var accion: (() -> Void)? = nil

    var body: some View {
        Button(role: .close) { accion?() ?? dismiss() } label: { Image(systemName: "xmark") }
            .accessibilityLabel(Text("Cerrar"))
    }
}

/// Confirmar un formulario: ✓, apagado hasta que se pueda guardar.
struct BotonConfirmar: View {
    let activo: Bool
    let accion: () -> Void

    var body: some View {
        Button(role: .confirm, action: accion) { Image(systemName: "checkmark") }
            .disabled(!activo)
            .accessibilityLabel(Text("Guardar"))
    }
}

extension View {
    /// Hoja de formulario Andrea: X a la izquierda, ✓ a la derecha, título centrado.
    func hojaFormulario(_ titulo: String, puedeGuardar: Bool, guardar: @escaping () -> Void) -> some View {
        navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { BotonCerrar() }
                ToolbarItem(placement: .topBarTrailing) { BotonConfirmar(activo: puedeGuardar, accion: guardar) }
            }
    }

    /// Hoja de consulta: X arriba a la derecha.
    func hojaConsulta(_ titulo: String) -> some View {
        navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { BotonCerrar() } }
    }
}

/// Aviso rojo abajo del formulario: «Te falta …».
struct AvisoFalta: View {
    let texto: LocalizedStringKey
    var body: some View {
        Label(texto, systemImage: "exclamationmark.triangle")
            .font(.app(.footnote, .medium))
            .foregroundStyle(Color.pRojo)
            .textCase(nil)
    }
}

// MARK: Pila de navegación

extension EnvironmentValues {
    /// La vista ya está dentro de una pila (p. ej. «Más» en iPhone): no abre otra.
    @Entry var dentroDePila = false
}

/// NavigationStack salvo que ya haya una por encima.
struct Pila<Contenido: View>: View {
    @Environment(\.dentroDePila) private var dentro
    @ViewBuilder let contenido: Contenido

    var body: some View {
        if dentro { contenido } else { NavigationStack { contenido } }
    }
}

/// Símbolo del sistema o imagen propia de Assets (p. ej. «IconoActivos», el brazo de la web).
struct Simbolo: View {
    let nombre: String
    var body: some View {
        if UIImage(named: nombre) != nil { Image(nombre).renderingMode(.template) } else { Image(systemName: nombre) }
    }
}

// MARK: Relieve (el de Andrea Reader: ficha del libro, temas blanco y negro puros)

/// Relieve con cualquier forma: color del fondo, canto de luz y sombra suave. Copia de `FondoRelieve`
/// de Andrea Reader (`ColoresTema.swift`).
struct FondoRelieve<Forma: InsettableShape>: View {
    @Environment(\.colorScheme) private var esquema
    let forma: Forma

    var body: some View {
        let oscuro = esquema == .dark
        forma
            .fill(oscuro ? Color.black : Color.white)
            .overlay(
                forma.strokeBorder(
                    LinearGradient(colors: oscuro ? [.white.opacity(0.18), .white.opacity(0.09)] : [.white, .black.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: oscuro ? 0.8 : 1)
            )
            .shadow(color: .black.opacity(oscuro ? 0.9 : 0.045), radius: oscuro ? 12 : 8, x: 0, y: oscuro ? 6 : 3)
            .shadow(color: .black.opacity(oscuro ? 0.6 : 0.03), radius: 1.5, x: 0, y: 1)
    }
}

extension View {
    /// Tarjeta con relieve de radio fijo.
    func relieve(_ radio: CGFloat = 16) -> some View {
        background(FondoRelieve(forma: RoundedRectangle(cornerRadius: radio, style: .continuous)))
    }
}

/// Fondo de una fila de lista agrupada con relieve: esquinas redondeadas solo arriba en la primera y abajo en la última,
/// como las secciones nativas (receta de Andrea: «filas agrupadas con esquinas distintas»).
struct FondoFilaRelieve: View {
    let primera: Bool
    let ultima: Bool
    var radio: CGFloat = 26

    var body: some View {
        // La forma se alarga por encima y por debajo (fuera de la fila) y se recorta en vertical: así solo se ve
        // el canto de los lados y, en la primera y la última, el de arriba y abajo. La sección parece una tarjeta.
        let extra: CGFloat = 40
        FondoRelieve(forma: UnevenRoundedRectangle(
            topLeadingRadius: primera ? radio : 0, bottomLeadingRadius: ultima ? radio : 0,
            bottomTrailingRadius: ultima ? radio : 0, topTrailingRadius: primera ? radio : 0, style: .continuous))
            .padding(.top, primera ? 0 : -extra)
            .padding(.bottom, ultima ? 0 : -extra)
            .mask(Rectangle().padding(.horizontal, -30).padding(.top, primera ? -30 : 0).padding(.bottom, ultima ? -30 : 0))
    }
}

extension View {
    /// Fila de lista con relieve según su posición en la sección.
    func filaRelieve(_ i: Int, de n: Int) -> some View {
        listRowBackground(FondoFilaRelieve(primera: i == 0, ultima: i == n - 1))
    }
}

/// Lista agrupada con relieve en todas sus secciones (sustituye a `List` y `Form` en toda la app):
/// cada sección se ve como una tarjeta de Andrea, en blanco o negro puros.
struct ListaRelieve<Contenido: View>: View {
    @ViewBuilder let contenido: Contenido

    var body: some View {
        List {
            ForEach(sections: contenido) { seccion in
                Section {
                    let filas = seccion.content
                    ForEach(Array(filas.enumerated()), id: \.element.id) { i, fila in
                        fila.filaRelieve(i, de: filas.count)
                    }
                } header: {
                    seccion.header
                } footer: {
                    seccion.footer
                }
            }
        }
    }
}
