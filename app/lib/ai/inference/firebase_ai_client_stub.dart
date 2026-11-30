import 'inference_client.dart';

InferenceClient? createFirebaseAIClient({
  required bool Function() allowCloud,
}) => null;

Future<OnDeviceModelStatus> firebaseOnDeviceModelStatus() async =>
    const OnDeviceModelStatus(
      false,
      'On-device inference is unavailable on this platform.',
    );
