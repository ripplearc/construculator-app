import 'package:equatable/equatable.dart';

/// An estimate as far as the company name is concerned.
class NamedEstimate extends Equatable {
  /// Creates a named estimate.
  const NamedEstimate({
    required this.id,
    required this.estimateName,
    this.preparedForName,
    this.companyName,
  });

  /// The estimate's id.
  final String id;

  /// The estimate's title.
  final String estimateName;

  /// The name printed under Prepared for, or null when none is chosen.
  final String? preparedForName;

  /// The estimate's own copy of the company name, or null when it has none.
  final String? companyName;

  @override
  List<Object?> get props => [id, estimateName, preparedForName, companyName];
}
