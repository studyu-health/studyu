import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:openfoodfacts/openfoodfacts.dart';
import 'package:studyu_app/screens/study/nutrition/portion_options.dart';

const foodProviderTimeout = Duration(seconds: 10);

List<OpenFoodFactsLanguage> openFoodFactsLanguages(String languageCode) {
  final language = LanguageHelper.fromJson(languageCode);
  return [
    if (language != OpenFoodFactsLanguage.UNDEFINED &&
        language != OpenFoodFactsLanguage.ENGLISH)
      language,
    OpenFoodFactsLanguage.ENGLISH,
  ];
}

const openFoodFactsSearchFields = [
  ProductField.NAME,
  ProductField.NAME_IN_LANGUAGES,
  ProductField.BRANDS,
  ProductField.BARCODE,
  ProductField.NUTRITION,
  ProductField.SERVING_SIZE,
  ProductField.SERVING_QUANTITY,
  ProductField.PACKAGING_QUANTITY,
  ProductField.QUANTITY,
  ProductField.IMAGE_FRONT_SMALL_URL,
];

// Request localized names and English in one request. Do not retry by language.
String? openFoodFactsProductName(Product product, String languageCode) {
  for (final language in openFoodFactsLanguages(languageCode)) {
    final name = product.productNameInLanguages?[language];
    if (name != null && name.trim().isNotEmpty) return name;
  }
  return product.productName;
}

Future<ProductResultV3> fetchOpenFoodFactsBarcode(
  String barcode, {
  required String languageCode,
}) async {
  final configuration = _BarcodeQuery(barcode, languageCode);
  final result = await OpenFoodAPIClient.getProductV3(configuration)
      .timeout(foodProviderTimeout);
  final product = result.product;
  if (product != null) {
    configuration.attachUnits([product]);
    product.productName = openFoodFactsProductName(product, languageCode);
  }
  return result;
}

// The SDK drops units and can omit quantities that use a decimal comma.
final _quantityFields = Expando<Map<String, dynamic>>();
Map<String, dynamic> openFoodFactsValues(Product product) => {
  ...product.toJson(),
  ...?_quantityFields[product],
};

Product withQuantityUnits(Product product, Map<String, dynamic> raw) {
  _quantityFields[product] = {
    for (final key in _fields)
      if (raw[key] is String) key: raw[key],
    for (final key in const ['serving_quantity', 'product_quantity'])
      key: ?positiveQuantity(raw[key]),
  };
  return product;
}

const _fields = ['serving_quantity_unit', 'product_quantity_unit'];

mixin _QuantityFields on AbstractQueryConfiguration {
  List<dynamic> _records = const [];

  @override
  Map<String, String> getParametersMap() {
    final params = super.getParametersMap();
    params['fields'] = [params['fields'], ..._fields].join(',');
    return params;
  }

  @override
  Future<http.Response> getResponse(
    User? user,
    UriProductHelper uriHelper,
  ) async {
    final response = await super.getResponse(user, uriHelper);
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      _records = json['products'] as List? ?? [json['product']];
    }
    return response;
  }

  void attachUnits(List<Product> products) {
    if (_records.length != products.length) return;
    for (final (index, product) in products.indexed) {
      final raw = _records[index];
      if (raw is Map<String, dynamic> && raw['code'] == product.barcode) {
        withQuantityUnits(product, raw);
      }
    }
  }
}

class _BarcodeQuery(super.barcode, String languageCode)
    extends ProductQueryConfiguration
    with _QuantityFields {
  this
    : super(
        languages: openFoodFactsLanguages(languageCode),
        fields: openFoodFactsSearchFields,
        version: ProductQueryVersion.v3_5,
      );
}

class _SearchQuery(String languageCode, String query, int page, int pageSize)
    extends ProductSearchQueryConfiguration
    with _QuantityFields {
  this
    : super(
        parametersList: [
          SearchTerms(terms: [query]),
          PageNumber(page: page),
          PageSize(size: pageSize),
        ],
        languages: openFoodFactsLanguages(languageCode),
        fields: openFoodFactsSearchFields,
        version: ProductQueryVersion.v3_5,
      );
}

Future<SearchResult> fetchOpenFoodFactsSearch(
  String languageCode,
  String query,
  int page,
  int pageSize,
) async {
  final configuration = _SearchQuery(languageCode, query, page, pageSize);
  final result = await OpenFoodAPIClient.searchProducts(null, configuration);
  configuration.attachUnits(result.products ?? []);
  return result;
}
