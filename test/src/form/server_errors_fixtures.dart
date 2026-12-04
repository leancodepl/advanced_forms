// A server that answers with a flat list of {code, message, propertyName},
// shared by the tests of `assignServerErrors`.
class ValidationError {
  const ValidationError(this.code, this.message, this.propertyName);
  final int code;
  final String message;
  final String propertyName;
}

abstract final class Codes {
  static const nameIsNullOrEmpty = 1;
  static const nameIsTooLong = 2;
  static const typeIsNullOrInvalid = 3;
  static const descriptionIsNullOrEmpty = 4;
  static const descriptionIsTooLong = 5;
  static const coverPhotoIsInvalid = 6;
  static const thumbnailIsInvalid = 7;
  static const addressIsNullOrEmpty = 8;
  static const addressIsTooLong = 9;
  static const locationIsNull = 10;
  static const locationLatitudeIsOutOfRange = 11;
  static const locationLongitudeIsOutOfRange = 12;
  static const providerLimitReached = 13; // belongs to no field
}
