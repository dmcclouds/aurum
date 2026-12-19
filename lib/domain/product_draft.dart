import 'package:meta/meta.dart';

import 'barcode_entry.dart';
import 'potency.dart';
import 'product.dart';

/// Where a pre-filled draft came from, so the confirm screen can say so.
enum DraftSource { typed, learnedBarcode, openFda, label, copy }

/// The fields capture can fill in before the user confirms: what a product
/// is, never where it is or how full it is.
@immutable
class ProductDraft {
  const ProductDraft({
    this.kind = ProductKind.single,
    this.name = '',
    this.potency,
    this.ingredients = const [],
    this.strength,
    this.maker,
    this.form,
    this.sizeAmount,
    this.sizeUnit,
    this.pelletSize,
    this.barcode,
    this.source = DraftSource.typed,
    this.nameChoices = const [],
    this.nameRead,
  });

  factory ProductDraft.fromBarcodeEntry(BarcodeEntry entry) => ProductDraft(
    kind: entry.kind,
    name: entry.name,
    potency: entry.potency,
    ingredients: entry.ingredients,
    strength: entry.strength,
    maker: entry.maker,
    form: entry.form,
    sizeAmount: entry.sizeAmount,
    sizeUnit: entry.sizeUnit,
    pelletSize: entry.pelletSize,
    barcode: entry.code,
    source: DraftSource.learnedBarcode,
  );

  /// Adding to a remedy page's product: everything that says what the product is,
  /// none of what is particular to the copied bottle (where it is, how many).
  factory ProductDraft.copyOf(Product product) => ProductDraft(
    kind: product.kind,
    name: product.name,
    potency: product.potency,
    ingredients: product.ingredients,
    strength: product.strength,
    maker: product.maker,
    form: product.form,
    sizeAmount: product.sizeAmount,
    sizeUnit: product.sizeUnit,
    pelletSize: product.pelletSize,
    barcode: product.barcode,
    source: DraftSource.copy,
  );

  final ProductKind kind;
  final String name;
  final Potency? potency;
  final List<Ingredient> ingredients;
  final String? strength;
  final String? maker;
  final String? form;
  final double? sizeAmount;
  final String? sizeUnit;
  final String? pelletSize;
  final String? barcode;
  final DraftSource source;

  /// Remedies a label could mean when it names none for certain, best
  /// first. The user picks one; [name] is blank until then.
  final List<String> nameChoices;

  /// The text on the label that [nameChoices] were read from ("Calcarea").
  final String? nameRead;

  bool get hasName => name.trim().isNotEmpty;

  ProductDraft copyWith({
    ProductKind? kind,
    String? name,
    Potency? Function()? potency,
    List<Ingredient>? ingredients,
    String? Function()? strength,
    String? Function()? maker,
    String? Function()? form,
    double? Function()? sizeAmount,
    String? Function()? sizeUnit,
    String? Function()? pelletSize,
    String? Function()? barcode,
    DraftSource? source,
    List<String>? nameChoices,
  }) => ProductDraft(
    kind: kind ?? this.kind,
    name: name ?? this.name,
    potency: potency == null ? this.potency : potency(),
    ingredients: ingredients ?? this.ingredients,
    strength: strength == null ? this.strength : strength(),
    maker: maker == null ? this.maker : maker(),
    form: form == null ? this.form : form(),
    sizeAmount: sizeAmount == null ? this.sizeAmount : sizeAmount(),
    sizeUnit: sizeUnit == null ? this.sizeUnit : sizeUnit(),
    pelletSize: pelletSize == null ? this.pelletSize : pelletSize(),
    barcode: barcode == null ? this.barcode : barcode(),
    source: source ?? this.source,
    nameChoices: nameChoices ?? this.nameChoices,
    nameRead: nameRead,
  );
}
