/// API error payload helpers (`/api/*` responses use camelCase).
library;

String? readApiErrorCode(Map<dynamic, dynamic> json) {
  final value = json['errorCode'];
  return value?.toString();
}

bool isApiErrorMetaKey(String key) {
  return key == 'errorCode' || key == 'message';
}
