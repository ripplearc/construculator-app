import 'package:equatable/equatable.dart';

/// What a person does on a project, as the code that is stored for it.
///
/// The app offers the roles in [values]. A contact written by a newer app can
/// hold another code, which is kept as it is; a screen shows it as [other].
class ProjectContactRole extends Equatable {
  /// The owner of the home.
  static const homeowner = ProjectContactRole('homeowner');

  /// The general contractor.
  static const generalContractor = ProjectContactRole('general_contractor');

  /// The manager of the property.
  static const propertyManager = ProjectContactRole('property_manager');

  /// The architect.
  static const architect = ProjectContactRole('architect');

  /// A subcontractor.
  static const subcontractor = ProjectContactRole('subcontractor');

  /// A supplier.
  static const supplier = ProjectContactRole('supplier');

  /// A role that is not listed. It can carry the person's own words for it.
  static const other = ProjectContactRole('other');

  /// The roles the app offers, in the order they are listed.
  static const values = [
    homeowner,
    generalContractor,
    propertyManager,
    architect,
    subcontractor,
    supplier,
    other,
  ];

  /// The code stored for the role.
  final String code;

  /// Creates the role stored as [code].
  const ProjectContactRole(this.code);

  @override
  List<Object?> get props => [code];
}
