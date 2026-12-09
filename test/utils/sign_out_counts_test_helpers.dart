import 'package:construculator/libraries/storage/sign_out_counts_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';

/// A real [SignOutCountsService] over [deviceSpace], or over a new fake device
/// space when none is given.
SignOutCountsService buildSignOutCountsService([
  FakeDeviceSpaceStorageService? deviceSpace,
]) =>
    // ignore: no_direct_instantiation, reason: the real counts service runs on the fake device space
    SignOutCountsService(
      deviceSpace: deviceSpace ?? FakeDeviceSpaceStorageService(),
    );
