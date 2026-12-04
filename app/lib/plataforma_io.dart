import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';

/// Guarda un archivo donde elija el usuario (escritorio).
Future<void> descargar(Uint8List bytes, String nombre, String tipo) async {
  final ruta = await FilePicker.platform.saveFile(fileName: nombre);
  if (ruta != null) await File(ruta).writeAsBytes(bytes);
}

/// Abre un enlace (`tel:`, mapas…) con el programa del sistema.
void abrirEnlace(String url) =>
    Process.run(Platform.isWindows ? 'explorer' : (Platform.isMacOS ? 'open' : 'xdg-open'), [url]);

void irA(String url) => abrirEnlace(url);

void marcarSesion(bool hay) {}

void ponerPestana(String icono, String titulo) {}

void quitarDeLaDireccion(String parametro) {}

/// Fuera del navegador no hay atajo: la foto se reduce en la app.
Future<Uint8List?> reducirJpeg(Uint8List bytes, int lado, double calidad) async => null;

/// La entrada del pulpo es solo para la web.
Widget pulpoEntrada(void Function(void Function(double t) dibujar) alMontar) => const SizedBox.shrink();
