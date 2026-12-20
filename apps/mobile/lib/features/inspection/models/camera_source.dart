enum CameraSource {
  helmet('Cámara del casco', apiValue: 'esp32'),
  phone('Cámara del celular', apiValue: 'push');

  const CameraSource(this.label, {required this.apiValue});

  final String label;

  /// What `POST /api/inspections/{id}/start` calls this camera.
  final String apiValue;
}
