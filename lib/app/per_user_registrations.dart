// coverage:ignore-file
import 'package:construculator/features/dashboard/dashboard_module.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/project/project_module.dart';
import 'package:construculator/libraries/calculation/calculation_library_module.dart';
import 'package:construculator/libraries/company/company_library_module.dart';
import 'package:construculator/libraries/config/build_features.dart';
import 'package:construculator/libraries/project/project_library_module.dart';
import 'package:construculator/libraries/session/session_module.dart';

/// Every per-user registration of the app, in the order they are added.
///
/// It lives in the app layer because the session also holds objects that
/// belong to features, and a library may not import a feature. `main` passes
/// this list to the session service. Tests that need the real objects pass it
/// to a session service too.
///
/// A build without the calculator adds none of its objects, so the compiler
/// can still drop the feature.
const List<PerUserRegistration> perUserRegistrations = [
  registerCompanyPerUserObjects,
  registerProjectPerUserObjects,
  registerProjectHeaderPerUserObjects,
  registerDashboardPerUserObjects,
  registerEstimationPerUserObjects,
  if (BuildFeatures.calculator) registerCalculationPerUserObjects,
];
