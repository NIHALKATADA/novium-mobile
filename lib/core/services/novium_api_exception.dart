class NoviumApiException implements Exception {
  NoviumApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
