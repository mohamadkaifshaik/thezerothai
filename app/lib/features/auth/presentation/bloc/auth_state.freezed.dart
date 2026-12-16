// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'auth_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$AuthState {

 AuthStatus get status; AppUser? get user; bool get isSubmitting; AuthSubmitAction? get submittingAction; bool get isSigningOut; AuthFailure? get failure;/// How the last signed-in session ended: [SessionEnd.userSignedOut]
/// after an `AuthSignOutRequested`, [SessionEnd.accountDeleted] after the
/// account-deletion flow, [SessionEnd.sessionLost] for every other
/// transition to no user (an auth stream error included). Set in the
/// same state that drops the user; null until a session has ended.
 SessionEnd? get lastSessionEnd;/// The last session ended because the server refused it with
/// SESSION_ENDED (a device was removed from the account on another
/// device; lane D PR 4, ruling 2): the sign-in screens show
/// [SessionEndedException.userMessage]. Set in the state that drops the
/// user, only for that cause; cleared when a user signs in.
 bool get signedOutByDeviceRemoval;/// The last session ended because THIS device removed another device
/// and the server signed every session out (`other_sessions_ended`; H1
/// revokes this device's sign-in too): the app signed out on purpose
/// ([AuthSignedOutAfterOwnRemoval]) and the sign-in screens show the
/// remover's notice. The end is [SessionEnd.sessionLost] (the vault is
/// closed and kept). Never set together with [signedOutByDeviceRemoval];
/// cleared when a user signs in.
 bool get signedOutAfterOwnRemoval;/// A sign-in was refused because the email already uses another sign-in
/// method (auth audit P2-2): the repository keeps the refused credential
/// and links it once the person signs in the way they did before. The
/// sign-in screens explain that; cleared when a user signs in or the
/// person dismisses it ([AuthPendingLinkDismissed]).
 bool get linkPending;
/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AuthStateCopyWith<AuthState> get copyWith => _$AuthStateCopyWithImpl<AuthState>(this as AuthState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as AuthState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is AuthState&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.user, _this.user) || other.user == _this.user)&&(identical(other.isSubmitting, _this.isSubmitting) || other.isSubmitting == _this.isSubmitting)&&(identical(other.submittingAction, _this.submittingAction) || other.submittingAction == _this.submittingAction)&&(identical(other.isSigningOut, _this.isSigningOut) || other.isSigningOut == _this.isSigningOut)&&(identical(other.failure, _this.failure) || other.failure == _this.failure)&&(identical(other.lastSessionEnd, _this.lastSessionEnd) || other.lastSessionEnd == _this.lastSessionEnd)&&(identical(other.signedOutByDeviceRemoval, _this.signedOutByDeviceRemoval) || other.signedOutByDeviceRemoval == _this.signedOutByDeviceRemoval)&&(identical(other.signedOutAfterOwnRemoval, _this.signedOutAfterOwnRemoval) || other.signedOutAfterOwnRemoval == _this.signedOutAfterOwnRemoval)&&(identical(other.linkPending, _this.linkPending) || other.linkPending == _this.linkPending));
}


@override
int get hashCode {
  final _this = this as AuthState;
  return Object.hash(runtimeType,_this.status,_this.user,_this.isSubmitting,_this.submittingAction,_this.isSigningOut,_this.failure,_this.lastSessionEnd,_this.signedOutByDeviceRemoval,_this.signedOutAfterOwnRemoval,_this.linkPending);
}

@override
String toString() {
  final _this = this as AuthState;
  return 'AuthState(status: ${_this.status}, user: ${_this.user}, isSubmitting: ${_this.isSubmitting}, submittingAction: ${_this.submittingAction}, isSigningOut: ${_this.isSigningOut}, failure: ${_this.failure}, lastSessionEnd: ${_this.lastSessionEnd}, signedOutByDeviceRemoval: ${_this.signedOutByDeviceRemoval}, signedOutAfterOwnRemoval: ${_this.signedOutAfterOwnRemoval}, linkPending: ${_this.linkPending})';
}


}

/// @nodoc
abstract mixin class $AuthStateCopyWith<$Res>  {
  factory $AuthStateCopyWith(AuthState value, $Res Function(AuthState) _then) = _$AuthStateCopyWithImpl;
@useResult
$Res call({
 AuthStatus status, AppUser? user, bool isSubmitting, AuthSubmitAction? submittingAction, bool isSigningOut, AuthFailure? failure, SessionEnd? lastSessionEnd, bool signedOutByDeviceRemoval, bool signedOutAfterOwnRemoval, bool linkPending
});


$AppUserCopyWith<$Res>? get user;$AuthFailureCopyWith<$Res>? get failure;

}
/// @nodoc
class _$AuthStateCopyWithImpl<$Res>
    implements $AuthStateCopyWith<$Res> {
  _$AuthStateCopyWithImpl(this._self, this._then);

  final AuthState _self;
  final $Res Function(AuthState) _then;

/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? user = freezed,Object? isSubmitting = null,Object? submittingAction = freezed,Object? isSigningOut = null,Object? failure = freezed,Object? lastSessionEnd = freezed,Object? signedOutByDeviceRemoval = null,Object? signedOutAfterOwnRemoval = null,Object? linkPending = null,}) {
  return _then(AuthState(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AuthStatus,user: freezed == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as AppUser?,isSubmitting: null == isSubmitting ? _self.isSubmitting : isSubmitting // ignore: cast_nullable_to_non_nullable
as bool,submittingAction: freezed == submittingAction ? _self.submittingAction : submittingAction // ignore: cast_nullable_to_non_nullable
as AuthSubmitAction?,isSigningOut: null == isSigningOut ? _self.isSigningOut : isSigningOut // ignore: cast_nullable_to_non_nullable
as bool,failure: freezed == failure ? _self.failure : failure // ignore: cast_nullable_to_non_nullable
as AuthFailure?,lastSessionEnd: freezed == lastSessionEnd ? _self.lastSessionEnd : lastSessionEnd // ignore: cast_nullable_to_non_nullable
as SessionEnd?,signedOutByDeviceRemoval: null == signedOutByDeviceRemoval ? _self.signedOutByDeviceRemoval : signedOutByDeviceRemoval // ignore: cast_nullable_to_non_nullable
as bool,signedOutAfterOwnRemoval: null == signedOutAfterOwnRemoval ? _self.signedOutAfterOwnRemoval : signedOutAfterOwnRemoval // ignore: cast_nullable_to_non_nullable
as bool,linkPending: null == linkPending ? _self.linkPending : linkPending // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}
/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AppUserCopyWith<$Res>? get user {
    if (_self.user == null) {
    return null;
  }

  return $AppUserCopyWith<$Res>(_self.user!, (value) {
    return _then(_self.copyWith(user: value));
  });
}/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AuthFailureCopyWith<$Res>? get failure {
    if (_self.failure == null) {
    return null;
  }

  return $AuthFailureCopyWith<$Res>(_self.failure!, (value) {
    return _then(_self.copyWith(failure: value));
  });
}
}


/// Adds pattern-matching-related methods to [AuthState].
extension AuthStatePatterns on AuthState {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _AuthState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _AuthState() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _AuthState value)  $default,){
final _that = this;
switch (_that) {
case _AuthState():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _AuthState value)?  $default,){
final _that = this;
switch (_that) {
case _AuthState() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( AuthStatus status,  AppUser? user,  bool isSubmitting,  AuthSubmitAction? submittingAction,  bool isSigningOut,  AuthFailure? failure,  SessionEnd? lastSessionEnd,  bool signedOutByDeviceRemoval,  bool signedOutAfterOwnRemoval,  bool linkPending)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _AuthState() when $default != null:
return $default(_that.status,_that.user,_that.isSubmitting,_that.submittingAction,_that.isSigningOut,_that.failure,_that.lastSessionEnd,_that.signedOutByDeviceRemoval,_that.signedOutAfterOwnRemoval,_that.linkPending);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( AuthStatus status,  AppUser? user,  bool isSubmitting,  AuthSubmitAction? submittingAction,  bool isSigningOut,  AuthFailure? failure,  SessionEnd? lastSessionEnd,  bool signedOutByDeviceRemoval,  bool signedOutAfterOwnRemoval,  bool linkPending)  $default,) {final _that = this;
switch (_that) {
case _AuthState():
return $default(_that.status,_that.user,_that.isSubmitting,_that.submittingAction,_that.isSigningOut,_that.failure,_that.lastSessionEnd,_that.signedOutByDeviceRemoval,_that.signedOutAfterOwnRemoval,_that.linkPending);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( AuthStatus status,  AppUser? user,  bool isSubmitting,  AuthSubmitAction? submittingAction,  bool isSigningOut,  AuthFailure? failure,  SessionEnd? lastSessionEnd,  bool signedOutByDeviceRemoval,  bool signedOutAfterOwnRemoval,  bool linkPending)?  $default,) {final _that = this;
switch (_that) {
case _AuthState() when $default != null:
return $default(_that.status,_that.user,_that.isSubmitting,_that.submittingAction,_that.isSigningOut,_that.failure,_that.lastSessionEnd,_that.signedOutByDeviceRemoval,_that.signedOutAfterOwnRemoval,_that.linkPending);case _:
  return null;

}
}

}

/// @nodoc


class _AuthState extends AuthState {
  const _AuthState({this.status = AuthStatus.unknown, this.user, this.isSubmitting = false, this.submittingAction, this.isSigningOut = false, this.failure, this.lastSessionEnd, this.signedOutByDeviceRemoval = false, this.signedOutAfterOwnRemoval = false, this.linkPending = false}): super._();
  

@override@JsonKey() final  AuthStatus status;
@override final  AppUser? user;
@override@JsonKey() final  bool isSubmitting;
@override final  AuthSubmitAction? submittingAction;
@override@JsonKey() final  bool isSigningOut;
@override final  AuthFailure? failure;
/// How the last signed-in session ended: [SessionEnd.userSignedOut]
/// after an `AuthSignOutRequested`, [SessionEnd.accountDeleted] after the
/// account-deletion flow, [SessionEnd.sessionLost] for every other
/// transition to no user (an auth stream error included). Set in the
/// same state that drops the user; null until a session has ended.
@override final  SessionEnd? lastSessionEnd;
/// The last session ended because the server refused it with
/// SESSION_ENDED (a device was removed from the account on another
/// device; lane D PR 4, ruling 2): the sign-in screens show
/// [SessionEndedException.userMessage]. Set in the state that drops the
/// user, only for that cause; cleared when a user signs in.
@override@JsonKey() final  bool signedOutByDeviceRemoval;
/// The last session ended because THIS device removed another device
/// and the server signed every session out (`other_sessions_ended`; H1
/// revokes this device's sign-in too): the app signed out on purpose
/// ([AuthSignedOutAfterOwnRemoval]) and the sign-in screens show the
/// remover's notice. The end is [SessionEnd.sessionLost] (the vault is
/// closed and kept). Never set together with [signedOutByDeviceRemoval];
/// cleared when a user signs in.
@override@JsonKey() final  bool signedOutAfterOwnRemoval;
/// A sign-in was refused because the email already uses another sign-in
/// method (auth audit P2-2): the repository keeps the refused credential
/// and links it once the person signs in the way they did before. The
/// sign-in screens explain that; cleared when a user signs in or the
/// person dismisses it ([AuthPendingLinkDismissed]).
@override@JsonKey() final  bool linkPending;

/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AuthStateCopyWith<_AuthState> get copyWith => __$AuthStateCopyWithImpl<_AuthState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _AuthState&&(identical(other.status, status) || other.status == status)&&(identical(other.user, user) || other.user == user)&&(identical(other.isSubmitting, isSubmitting) || other.isSubmitting == isSubmitting)&&(identical(other.submittingAction, submittingAction) || other.submittingAction == submittingAction)&&(identical(other.isSigningOut, isSigningOut) || other.isSigningOut == isSigningOut)&&(identical(other.failure, failure) || other.failure == failure)&&(identical(other.lastSessionEnd, lastSessionEnd) || other.lastSessionEnd == lastSessionEnd)&&(identical(other.signedOutByDeviceRemoval, signedOutByDeviceRemoval) || other.signedOutByDeviceRemoval == signedOutByDeviceRemoval)&&(identical(other.signedOutAfterOwnRemoval, signedOutAfterOwnRemoval) || other.signedOutAfterOwnRemoval == signedOutAfterOwnRemoval)&&(identical(other.linkPending, linkPending) || other.linkPending == linkPending));
}


@override
int get hashCode {
    return Object.hash(runtimeType,status,user,isSubmitting,submittingAction,isSigningOut,failure,lastSessionEnd,signedOutByDeviceRemoval,signedOutAfterOwnRemoval,linkPending);
}

@override
String toString() {
    return 'AuthState(status: $status, user: $user, isSubmitting: $isSubmitting, submittingAction: $submittingAction, isSigningOut: $isSigningOut, failure: $failure, lastSessionEnd: $lastSessionEnd, signedOutByDeviceRemoval: $signedOutByDeviceRemoval, signedOutAfterOwnRemoval: $signedOutAfterOwnRemoval, linkPending: $linkPending)';
}


}

/// @nodoc
abstract mixin class _$AuthStateCopyWith<$Res> implements $AuthStateCopyWith<$Res> {
  factory _$AuthStateCopyWith(_AuthState value, $Res Function(_AuthState) _then) = __$AuthStateCopyWithImpl;
@override @useResult
$Res call({
 AuthStatus status, AppUser? user, bool isSubmitting, AuthSubmitAction? submittingAction, bool isSigningOut, AuthFailure? failure, SessionEnd? lastSessionEnd, bool signedOutByDeviceRemoval, bool signedOutAfterOwnRemoval, bool linkPending
});


@override $AppUserCopyWith<$Res>? get user;@override $AuthFailureCopyWith<$Res>? get failure;

}
/// @nodoc
class __$AuthStateCopyWithImpl<$Res>
    implements _$AuthStateCopyWith<$Res> {
  __$AuthStateCopyWithImpl(this._self, this._then);

  final _AuthState _self;
  final $Res Function(_AuthState) _then;

/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? user = freezed,Object? isSubmitting = null,Object? submittingAction = freezed,Object? isSigningOut = null,Object? failure = freezed,Object? lastSessionEnd = freezed,Object? signedOutByDeviceRemoval = null,Object? signedOutAfterOwnRemoval = null,Object? linkPending = null,}) {
  return _then(_AuthState(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AuthStatus,user: freezed == user ? _self.user : user // ignore: cast_nullable_to_non_nullable
as AppUser?,isSubmitting: null == isSubmitting ? _self.isSubmitting : isSubmitting // ignore: cast_nullable_to_non_nullable
as bool,submittingAction: freezed == submittingAction ? _self.submittingAction : submittingAction // ignore: cast_nullable_to_non_nullable
as AuthSubmitAction?,isSigningOut: null == isSigningOut ? _self.isSigningOut : isSigningOut // ignore: cast_nullable_to_non_nullable
as bool,failure: freezed == failure ? _self.failure : failure // ignore: cast_nullable_to_non_nullable
as AuthFailure?,lastSessionEnd: freezed == lastSessionEnd ? _self.lastSessionEnd : lastSessionEnd // ignore: cast_nullable_to_non_nullable
as SessionEnd?,signedOutByDeviceRemoval: null == signedOutByDeviceRemoval ? _self.signedOutByDeviceRemoval : signedOutByDeviceRemoval // ignore: cast_nullable_to_non_nullable
as bool,signedOutAfterOwnRemoval: null == signedOutAfterOwnRemoval ? _self.signedOutAfterOwnRemoval : signedOutAfterOwnRemoval // ignore: cast_nullable_to_non_nullable
as bool,linkPending: null == linkPending ? _self.linkPending : linkPending // ignore: cast_nullable_to_non_nullable
as bool,
  ));
}

/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AppUserCopyWith<$Res>? get user {
    if (_self.user == null) {
    return null;
  }

  return $AppUserCopyWith<$Res>(_self.user!, (value) {
    return _then(_self.copyWith(user: value));
  });
}/// Create a copy of AuthState
/// with the given fields replaced by the non-null parameter values.
@override
@pragma('vm:prefer-inline')
$AuthFailureCopyWith<$Res>? get failure {
    if (_self.failure == null) {
    return null;
  }

  return $AuthFailureCopyWith<$Res>(_self.failure!, (value) {
    return _then(_self.copyWith(failure: value));
  });
}
}

// dart format on
