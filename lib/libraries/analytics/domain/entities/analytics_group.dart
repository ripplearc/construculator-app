import 'package:construculator/libraries/analytics/domain/utils/unmodifiable_map_view.dart';
import 'package:equatable/equatable.dart';

/// One group the current user belongs to, such as a project or a company.
class AnalyticsGroup extends Equatable {
  /// Creates an [AnalyticsGroup] of type [groupType] identified by
  /// [groupKey], with optional group [properties].
  const AnalyticsGroup({
    required this.groupType,
    required this.groupKey,
    Map<String, dynamic>? properties,
  })
    // ignore: prefer_initializing_formals
    : _properties = properties;

  /// The kind of group, e.g. `project`.
  final String groupType;

  /// Identifies the group within its [groupType].
  final String groupKey;

  final Map<String, dynamic>? _properties;

  /// Properties set on the group, or `null` to set none.
  Map<String, dynamic>? get properties => _properties?.unmodifiableView;

  @override
  List<Object?> get props => [groupType, groupKey, _properties];
}
