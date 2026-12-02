import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

class Gps {
  final double lat, lng, accuracy;
  final DateTime at;
  Gps(this.lat, this.lng, this.accuracy, this.at);
}

/// Position GPS actuelle (HTTPS obligatoire sur le web). Lance un message lisible en cas d'échec.
Future<Gps> getGps() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw 'Localisation désactivée sur l\'appareil';
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
    throw 'Permission de localisation refusée (autorisez-la dans les réglages du navigateur)';
  }
  final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
  return Gps(pos.latitude, pos.longitude, pos.accuracy, DateTime.now());
}

/// Photo du compteur, réduite (≈ 900 px) et renvoyée en base64. Null si l'agent annule.
Future<String?> takePhoto() async {
  final f = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 900, maxHeight: 900, imageQuality: 55);
  if (f == null) return null;
  final b = base64Encode(await f.readAsBytes());
  if (b.length > 400000) throw 'Photo trop lourde (${(b.length / 1024).round()} Ko). Reprenez-la de moins près ou avec moins de détails.';
  return b;
}
