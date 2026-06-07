import 'exceptions.dart';

/// Base failure class
abstract class Failure {
  final String message;
  final String? code;

  const Failure(this.message, {this.code});
}

class ServerFailure extends Failure {
  const ServerFailure(super.message, {super.code});
}

class CacheFailure extends Failure {
  const CacheFailure(super.message, {super.code});
}

class NetworkFailure extends Failure {
  const NetworkFailure(super.message, {super.code});
}

class AuthFailure extends Failure {
  const AuthFailure(super.message, {super.code});
}

/// Helper to convert exceptions to failures
Failure exceptionToFailure(AppException exception) {
  return switch (exception) {
    ServerException() => ServerFailure(exception.message, code: exception.code),
    CacheException() => CacheFailure(exception.message, code: exception.code),
    NetworkException() => NetworkFailure(exception.message, code: exception.code),
    AuthException() => AuthFailure(exception.message, code: exception.code),
    _ => ServerFailure(exception.message, code: exception.code),
  };
}
