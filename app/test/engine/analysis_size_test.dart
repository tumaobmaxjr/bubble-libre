// The plugin gives the frame stream the photo's size setting (CameraX then sends 640x480); capture.dart swaps in a
// stream of its own size. The native objects are faked: what this holds is the plugin's surface we lean on.
import 'package:bubblelibre/engine/capture.dart';
import 'package:camera_android_camerax/camera_android_camerax.dart';
// ignore: implementation_imports
import 'package:camera_android_camerax/src/camerax_library.dart';
import 'package:flutter_test/flutter_test.dart';

class _Size extends Fake implements CameraSize {
  _Size(this.width, this.height);
  @override
  final int width, height;
}

class _Strategy extends Fake implements ResolutionStrategy {
  _Strategy(this.bound);
  final CameraSize bound;
}

class _Aspect extends Fake implements AspectRatioStrategy {}

class _Selector extends Fake implements ResolutionSelector {
  _Selector(this.strategy);
  final ResolutionStrategy? strategy;
}

class _Analysis extends Fake implements ImageAnalysis {
  _Analysis([this.selector]);
  final ResolutionSelector? selector;
}

class _Provider extends Fake implements ProcessCameraProvider {
  final unbound = <UseCase>[];
  @override
  Future<void> unbind(List<UseCase> useCases) async => unbound.addAll(useCases);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(PigeonOverrides.pigeon_reset);

  test('the frame stream asks for 1280x960 of its own and the plugin\'s is let go', () async {
    PigeonOverrides.cameraSize_new = ({required width, required height}) => _Size(width, height);
    PigeonOverrides.resolutionStrategy_new = ({required boundSize, required fallbackRule}) => _Strategy(boundSize);
    PigeonOverrides.aspectRatioStrategy_new = ({required preferredAspectRatio, required fallbackRule}) => _Aspect();
    PigeonOverrides.resolutionSelector_new =
        ({resolutionFilter, resolutionStrategy, allowedResolutionMode, aspectRatioStrategy}) => _Selector(resolutionStrategy);
    PigeonOverrides.imageAnalysis_new =
        ({resolutionSelector, targetRotation, targetFpsRange, outputImageFormat}) => _Analysis(resolutionSelector);
    final old = _Analysis(), provider = _Provider();
    final plugin = AndroidCameraCameraX()
      ..imageAnalysis = old
      ..processCameraProvider = provider;

    await widenAnalysis(plugin);

    expect(provider.unbound, [old]);
    final size = ((plugin.imageAnalysis! as _Analysis).selector! as _Selector).strategy! as _Strategy;
    expect((size.bound.width, size.bound.height), (1280, 960));
  });
}
