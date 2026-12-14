import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';

/// Friendly text for a failed appeal. Never the server's message.
String appealErrorMessage(AppException error) => switch (error) {
  ModerationConflictException() =>
    'This decision was already appealed or can no longer be appealed.',
  NotFoundException() => 'This decision is no longer on your account.',
  ValidationException() => 'Check your appeal and try again.',
  IdempotencyKeyReusedException() => 'Edit your appeal and send it again.',
  _ => commonActionErrorMessage(
    error,
    fallback: "Couldn't send your appeal. Please try again.",
  ),
};
