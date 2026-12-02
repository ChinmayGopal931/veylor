import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void mockAddressScanCamera() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const camera = {
    'id': 'desktop-camera',
    'name': 'Desktop camera',
    'facing': 2,
    'isDefault': true,
  };
  const method = MethodChannel('dev.steenbakker.mobile_scanner/scanner/method');
  messenger.setMockMethodCallHandler(
    method,
    (call) async => switch (call.method) {
      'state' => 1,
      'request' => true,
      'getAvailableCameras' => [camera],
      'start' => {
        'textureId': 1,
        'camera': camera,
        'cameraDirection': 2,
        'numberOfCameras': 1,
        'size': {'width': 640.0, 'height': 480.0},
      },
      _ => null,
    },
  );
  addTearDown(() => messenger.setMockMethodCallHandler(method, null));
  for (final suffix in ['event', 'deviceOrientation']) {
    final channel = MethodChannel(
      'dev.steenbakker.mobile_scanner/scanner/$suffix',
    );
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }
}
