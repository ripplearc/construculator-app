import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_quantity_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/printed_name_extension.dart';
import 'package:equatable/equatable.dart';

/// The estimate number and send date printed under the estimate name.
class PreviewReference extends Equatable {
  /// The estimate number the server gave the send.
  final int number;

  /// The moment of the send.
  final DateTime sentAt;

  /// Creates a reference.
  const PreviewReference({required this.number, required this.sentAt});

  @override
  List<Object?> get props => [number, sentAt];
}

/// A photo in the document's photo section.
class PreviewPhoto extends Equatable {
  /// Identifies the photo.
  final String id;

  /// Creates a photo.
  const PreviewPhoto({required this.id});

  @override
  List<Object?> get props => [id];
}

/// The document the client gets, as the Preview page shows it.
class PreviewDocument extends Equatable {
  /// The company name in the letterhead, or null while it is not set.
  final String? companyName;

  /// The estimate's name, printed under the company name.
  final String estimateName;

  /// The name under "Prepared for", or null while it is not set.
  final String? preparedForName;

  /// The number and date of the last send, or null before the first send.
  final PreviewReference? reference;

  /// The last day the sent estimate is valid, or null before the first send.
  final DateTime? validUntil;

  /// The scope of work text, or null while it is empty.
  final String? scopeOfWork;

  /// Whether this detail level prints the terms.
  final bool showsTerms;

  /// The terms text, or null while it is empty.
  final String? terms;

  /// The price list, or null at a level that does not build one yet.
  final PreviewPriceList? priceList;

  /// The quantity list, or null at a level that does not print one.
  final PreviewQuantityList? quantityList;

  /// Whether the reference line names a scope instead of an estimate, as the
  /// Quantities level does.
  final bool referenceIsScope;

  /// Whether this detail level prints "Valid until".
  final bool showsValidUntil;

  /// The photos in the document. No photo section is built yet.
  // TODO: [CA-1619] Read the photos and show the Photos section. https://ripplearc.youtrack.cloud/issue/CA-1619
  final List<PreviewPhoto> photos;

  /// Creates a document.
  const PreviewDocument({
    required this.estimateName,
    required this.showsTerms,
    required this.priceList,
    this.companyName,
    this.preparedForName,
    this.reference,
    this.validUntil,
    this.scopeOfWork,
    this.terms,
    this.quantityList,
    this.referenceIsScope = false,
    this.showsValidUntil = true,
    this.photos = const [],
  });

  /// The first word of [preparedForName], which names the client in the page
  /// title and the lines under it, or null while no name is set.
  String? get preparedForFirstName => preparedForName.firstWord;

  @override
  List<Object?> get props => [
    companyName,
    estimateName,
    preparedForName,
    reference,
    validUntil,
    scopeOfWork,
    showsTerms,
    terms,
    priceList,
    quantityList,
    referenceIsScope,
    showsValidUntil,
    photos,
  ];
}
