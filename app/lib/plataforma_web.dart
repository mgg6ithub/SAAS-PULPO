import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Descarga un archivo desde el navegador.
Future<void> descargar(Uint8List bytes, String nombre, String tipo) async {
  final url = web.URL.createObjectURL(web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: tipo)));
  web.HTMLAnchorElement()
    ..href = url
    ..download = nombre
    ..click();
  web.URL.revokeObjectURL(url);
}

/// Abre un enlace (`tel:`, mapas…) en una pestaña nueva o en la app que lo maneje.
void abrirEnlace(String url) => web.window.open(url, '_blank');

/// Va a otra web en esta misma pestaña (p. ej. volver a la landing).
void irA(String url) => web.window.location.href = url;

/// Avisa a la landing (pultec.io) de que hay sesión para que ponga «Ir a Pultec». Solo un 1, sin datos de la cuenta.
void marcarSesion(bool hay) {
  if (!web.window.location.hostname.endsWith('pultec.io')) return;
  web.document.cookie =
      'pultec_sesion=1; Domain=.pultec.io; Path=/; SameSite=Lax; Secure; Max-Age=${hay ? 31536000 : 0}';
}

/// Cambia el icono y el título de la pestaña (Pultec compila con el `web/` de Pultec).
void ponerPestana(String icono, String titulo) {
  (web.document.querySelector('link[rel="icon"]') as web.HTMLLinkElement?)?.href = icono;
  web.document.title = titulo;
}

/// Quita un parámetro de la dirección sin recargar (p. ej. `?pago=ok` al volver de Stripe: un F5 no lo repite).
void quitarDeLaDireccion(String parametro) {
  final u = Uri.base;
  if (!u.queryParameters.containsKey(parametro)) return;
  final limpia = u.replace(queryParameters: Map.of(u.queryParameters)..remove(parametro));
  web.window.history.replaceState(null, '', limpia.toString().replaceFirst(RegExp(r'\?$'), ''));
}

/// Reduce una imagen a [lado] px por el lado largo y la pasa a JPEG con el propio navegador, que lo hace sin parar
/// la pantalla. null = este navegador no puede (se hace entonces en la app).
Future<Uint8List?> reducirJpeg(Uint8List bytes, int lado, double calidad) async {
  try {
    final imagen = await web.window.createImageBitmap(web.Blob([bytes.toJS].toJS)).toDart;
    final k = min(1.0, lado / max(imagen.width, imagen.height));
    final ancho = (imagen.width * k).round(), alto = (imagen.height * k).round();
    final lienzo = web.OffscreenCanvas(ancho, alto);
    final dibujo = lienzo.getContext('2d')! as web.OffscreenCanvasRenderingContext2D;
    // Fondo blanco: lo transparente saldría negro en JPEG.
    dibujo
      ..fillStyle = 'white'.toJS
      ..fillRect(0, 0, ancho, alto)
      ..drawImage(imagen, 0, 0, ancho, alto);
    imagen.close();
    final jpg = await lienzo.convertToBlob(web.ImageEncodeOptions(type: 'image/jpeg', quality: calidad)).toDart;
    return (await jpg.arrayBuffer().toDart).toDart.asUint8List();
  } catch (_) {
    return null;
  }
}

@JS('pulpoEntrada')
external _PulpoEntrada _pulpoEntrada(web.HTMLElement contenedor);

extension type _PulpoEntrada(JSObject _) implements JSObject {
  external web.SVGSVGElement get svg;
  external void dibujar(double t);
}

/// Pulpo de la entrada en HTML/SVG (`web/entrada-pulpo.js`, el mismo que la landing). Al montarse da a [alMontar] la
/// función que lo dibuja en el instante t (ms). Los clics pasan a Flutter.
Widget pulpoEntrada(void Function(void Function(double t) dibujar) alMontar) => HtmlElementView.fromTagName(
  tagName: 'div',
  onElementCreated: (el) {
    final div = el as web.HTMLElement;
    div.style
      ..width = '100%'
      ..height = '100%'
      ..pointerEvents = 'none';
    final p = _pulpoEntrada(div);
    p.svg.style
      ..width = '100%'
      ..height = '100%'
      ..overflow = 'visible';
    alMontar((t) => p.dibujar(t));
  },
);
