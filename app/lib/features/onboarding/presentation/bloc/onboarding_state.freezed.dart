// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'onboarding_state.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
T _$identity<T>(T value) => value;
/// @nodoc
mixin _$OnboardingState {

 OnboardingStatus get status; identity.Profile? get profile; String get handle; String get displayName; String get bio; HandleCheckStatus get handleCheckStatus; String get handleCheckMessage; List<String> get handleSuggestions; bool get isSubmitting; AppException? get error; Set<String> get enabledFeatures; Set<String> get featuresNeedingUpdate; int get unreadNotificationCount; int get unreadConversationCount; int get pendingFollowRequestCount; bool get accountRestricted; bool get signInMethodsNeedReview; bool get signInMethodUnconfirmed; bool get refreshFailed; bool get refreshing; bool get flagsPending; bool get photoStepPending; bool get areaStepPending; bool get communitiesStepPending; int get flagsGeneration;
/// Create a copy of OnboardingState
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$OnboardingStateCopyWith<OnboardingState> get copyWith => _$OnboardingStateCopyWithImpl<OnboardingState>(this as OnboardingState, _$identity);



@override
bool operator ==(Object other) {
  final _this = this as OnboardingState;
  return identical(this, other) || (other.runtimeType == runtimeType&&other is OnboardingState&&(identical(other.status, _this.status) || other.status == _this.status)&&(identical(other.profile, _this.profile) || other.profile == _this.profile)&&(identical(other.handle, _this.handle) || other.handle == _this.handle)&&(identical(other.displayName, _this.displayName) || other.displayName == _this.displayName)&&(identical(other.bio, _this.bio) || other.bio == _this.bio)&&(identical(other.handleCheckStatus, _this.handleCheckStatus) || other.handleCheckStatus == _this.handleCheckStatus)&&(identical(other.handleCheckMessage, _this.handleCheckMessage) || other.handleCheckMessage == _this.handleCheckMessage)&&const DeepCollectionEquality().equals(other.handleSuggestions, _this.handleSuggestions)&&(identical(other.isSubmitting, _this.isSubmitting) || other.isSubmitting == _this.isSubmitting)&&(identical(other.error, _this.error) || other.error == _this.error)&&const DeepCollectionEquality().equals(other.enabledFeatures, _this.enabledFeatures)&&const DeepCollectionEquality().equals(other.featuresNeedingUpdate, _this.featuresNeedingUpdate)&&(identical(other.unreadNotificationCount, _this.unreadNotificationCount) || other.unreadNotificationCount == _this.unreadNotificationCount)&&(identical(other.unreadConversationCount, _this.unreadConversationCount) || other.unreadConversationCount == _this.unreadConversationCount)&&(identical(other.pendingFollowRequestCount, _this.pendingFollowRequestCount) || other.pendingFollowRequestCount == _this.pendingFollowRequestCount)&&(identical(other.accountRestricted, _this.accountRestricted) || other.accountRestricted == _this.accountRestricted)&&(identical(other.signInMethodsNeedReview, _this.signInMethodsNeedReview) || other.signInMethodsNeedReview == _this.signInMethodsNeedReview)&&(identical(other.signInMethodUnconfirmed, _this.signInMethodUnconfirmed) || other.signInMethodUnconfirmed == _this.signInMethodUnconfirmed)&&(identical(other.refreshFailed, _this.refreshFailed) || other.refreshFailed == _this.refreshFailed)&&(identical(other.refreshing, _this.refreshing) || other.refreshing == _this.refreshing)&&(identical(other.flagsPending, _this.flagsPending) || other.flagsPending == _this.flagsPending)&&(identical(other.photoStepPending, _this.photoStepPending) || other.photoStepPending == _this.photoStepPending)&&(identical(other.areaStepPending, _this.areaStepPending) || other.areaStepPending == _this.areaStepPending)&&(identical(other.communitiesStepPending, _this.communitiesStepPending) || other.communitiesStepPending == _this.communitiesStepPending)&&(identical(other.flagsGeneration, _this.flagsGeneration) || other.flagsGeneration == _this.flagsGeneration));
}


@override
int get hashCode {
  final _this = this as OnboardingState;
  return Object.hashAll([runtimeType,_this.status,_this.profile,_this.handle,_this.displayName,_this.bio,_this.handleCheckStatus,_this.handleCheckMessage,const DeepCollectionEquality().hash(_this.handleSuggestions),_this.isSubmitting,_this.error,const DeepCollectionEquality().hash(_this.enabledFeatures),const DeepCollectionEquality().hash(_this.featuresNeedingUpdate),_this.unreadNotificationCount,_this.unreadConversationCount,_this.pendingFollowRequestCount,_this.accountRestricted,_this.signInMethodsNeedReview,_this.signInMethodUnconfirmed,_this.refreshFailed,_this.refreshing,_this.flagsPending,_this.photoStepPending,_this.areaStepPending,_this.communitiesStepPending,_this.flagsGeneration]);
}

@override
String toString() {
  final _this = this as OnboardingState;
  return 'OnboardingState(status: ${_this.status}, profile: ${_this.profile}, handle: ${_this.handle}, displayName: ${_this.displayName}, bio: ${_this.bio}, handleCheckStatus: ${_this.handleCheckStatus}, handleCheckMessage: ${_this.handleCheckMessage}, handleSuggestions: ${_this.handleSuggestions}, isSubmitting: ${_this.isSubmitting}, error: ${_this.error}, enabledFeatures: ${_this.enabledFeatures}, featuresNeedingUpdate: ${_this.featuresNeedingUpdate}, unreadNotificationCount: ${_this.unreadNotificationCount}, unreadConversationCount: ${_this.unreadConversationCount}, pendingFollowRequestCount: ${_this.pendingFollowRequestCount}, accountRestricted: ${_this.accountRestricted}, signInMethodsNeedReview: ${_this.signInMethodsNeedReview}, signInMethodUnconfirmed: ${_this.signInMethodUnconfirmed}, refreshFailed: ${_this.refreshFailed}, refreshing: ${_this.refreshing}, flagsPending: ${_this.flagsPending}, photoStepPending: ${_this.photoStepPending}, areaStepPending: ${_this.areaStepPending}, communitiesStepPending: ${_this.communitiesStepPending}, flagsGeneration: ${_this.flagsGeneration})';
}


}

/// @nodoc
abstract mixin class $OnboardingStateCopyWith<$Res>  {
  factory $OnboardingStateCopyWith(OnboardingState value, $Res Function(OnboardingState) _then) = _$OnboardingStateCopyWithImpl;
@useResult
$Res call({
 OnboardingStatus status, identity.Profile? profile, String handle, String displayName, String bio, HandleCheckStatus handleCheckStatus, String handleCheckMessage, List<String> handleSuggestions, bool isSubmitting, AppException? error, Set<String> enabledFeatures, Set<String> featuresNeedingUpdate, int unreadNotificationCount, int unreadConversationCount, int pendingFollowRequestCount, bool accountRestricted, bool signInMethodsNeedReview, bool signInMethodUnconfirmed, bool refreshFailed, bool refreshing, bool flagsPending, bool photoStepPending, bool areaStepPending, bool communitiesStepPending, int flagsGeneration
});




}
/// @nodoc
class _$OnboardingStateCopyWithImpl<$Res>
    implements $OnboardingStateCopyWith<$Res> {
  _$OnboardingStateCopyWithImpl(this._self, this._then);

  final OnboardingState _self;
  final $Res Function(OnboardingState) _then;

/// Create a copy of OnboardingState
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? status = null,Object? profile = freezed,Object? handle = null,Object? displayName = null,Object? bio = null,Object? handleCheckStatus = null,Object? handleCheckMessage = null,Object? handleSuggestions = null,Object? isSubmitting = null,Object? error = freezed,Object? enabledFeatures = null,Object? featuresNeedingUpdate = null,Object? unreadNotificationCount = null,Object? unreadConversationCount = null,Object? pendingFollowRequestCount = null,Object? accountRestricted = null,Object? signInMethodsNeedReview = null,Object? signInMethodUnconfirmed = null,Object? refreshFailed = null,Object? refreshing = null,Object? flagsPending = null,Object? photoStepPending = null,Object? areaStepPending = null,Object? communitiesStepPending = null,Object? flagsGeneration = null,}) {
  return _then(OnboardingState(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OnboardingStatus,profile: freezed == profile ? _self.profile : profile // ignore: cast_nullable_to_non_nullable
as identity.Profile?,handle: null == handle ? _self.handle : handle // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,bio: null == bio ? _self.bio : bio // ignore: cast_nullable_to_non_nullable
as String,handleCheckStatus: null == handleCheckStatus ? _self.handleCheckStatus : handleCheckStatus // ignore: cast_nullable_to_non_nullable
as HandleCheckStatus,handleCheckMessage: null == handleCheckMessage ? _self.handleCheckMessage : handleCheckMessage // ignore: cast_nullable_to_non_nullable
as String,handleSuggestions: null == handleSuggestions ? _self.handleSuggestions : handleSuggestions // ignore: cast_nullable_to_non_nullable
as List<String>,isSubmitting: null == isSubmitting ? _self.isSubmitting : isSubmitting // ignore: cast_nullable_to_non_nullable
as bool,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,enabledFeatures: null == enabledFeatures ? _self.enabledFeatures : enabledFeatures // ignore: cast_nullable_to_non_nullable
as Set<String>,featuresNeedingUpdate: null == featuresNeedingUpdate ? _self.featuresNeedingUpdate : featuresNeedingUpdate // ignore: cast_nullable_to_non_nullable
as Set<String>,unreadNotificationCount: null == unreadNotificationCount ? _self.unreadNotificationCount : unreadNotificationCount // ignore: cast_nullable_to_non_nullable
as int,unreadConversationCount: null == unreadConversationCount ? _self.unreadConversationCount : unreadConversationCount // ignore: cast_nullable_to_non_nullable
as int,pendingFollowRequestCount: null == pendingFollowRequestCount ? _self.pendingFollowRequestCount : pendingFollowRequestCount // ignore: cast_nullable_to_non_nullable
as int,accountRestricted: null == accountRestricted ? _self.accountRestricted : accountRestricted // ignore: cast_nullable_to_non_nullable
as bool,signInMethodsNeedReview: null == signInMethodsNeedReview ? _self.signInMethodsNeedReview : signInMethodsNeedReview // ignore: cast_nullable_to_non_nullable
as bool,signInMethodUnconfirmed: null == signInMethodUnconfirmed ? _self.signInMethodUnconfirmed : signInMethodUnconfirmed // ignore: cast_nullable_to_non_nullable
as bool,refreshFailed: null == refreshFailed ? _self.refreshFailed : refreshFailed // ignore: cast_nullable_to_non_nullable
as bool,refreshing: null == refreshing ? _self.refreshing : refreshing // ignore: cast_nullable_to_non_nullable
as bool,flagsPending: null == flagsPending ? _self.flagsPending : flagsPending // ignore: cast_nullable_to_non_nullable
as bool,photoStepPending: null == photoStepPending ? _self.photoStepPending : photoStepPending // ignore: cast_nullable_to_non_nullable
as bool,areaStepPending: null == areaStepPending ? _self.areaStepPending : areaStepPending // ignore: cast_nullable_to_non_nullable
as bool,communitiesStepPending: null == communitiesStepPending ? _self.communitiesStepPending : communitiesStepPending // ignore: cast_nullable_to_non_nullable
as bool,flagsGeneration: null == flagsGeneration ? _self.flagsGeneration : flagsGeneration // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [OnboardingState].
extension OnboardingStatePatterns on OnboardingState {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _OnboardingState value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _OnboardingState() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _OnboardingState value)  $default,){
final _that = this;
switch (_that) {
case _OnboardingState():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _OnboardingState value)?  $default,){
final _that = this;
switch (_that) {
case _OnboardingState() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( OnboardingStatus status,  identity.Profile? profile,  String handle,  String displayName,  String bio,  HandleCheckStatus handleCheckStatus,  String handleCheckMessage,  List<String> handleSuggestions,  bool isSubmitting,  AppException? error,  Set<String> enabledFeatures,  Set<String> featuresNeedingUpdate,  int unreadNotificationCount,  int unreadConversationCount,  int pendingFollowRequestCount,  bool accountRestricted,  bool signInMethodsNeedReview,  bool signInMethodUnconfirmed,  bool refreshFailed,  bool refreshing,  bool flagsPending,  bool photoStepPending,  bool areaStepPending,  bool communitiesStepPending,  int flagsGeneration)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _OnboardingState() when $default != null:
return $default(_that.status,_that.profile,_that.handle,_that.displayName,_that.bio,_that.handleCheckStatus,_that.handleCheckMessage,_that.handleSuggestions,_that.isSubmitting,_that.error,_that.enabledFeatures,_that.featuresNeedingUpdate,_that.unreadNotificationCount,_that.unreadConversationCount,_that.pendingFollowRequestCount,_that.accountRestricted,_that.signInMethodsNeedReview,_that.signInMethodUnconfirmed,_that.refreshFailed,_that.refreshing,_that.flagsPending,_that.photoStepPending,_that.areaStepPending,_that.communitiesStepPending,_that.flagsGeneration);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( OnboardingStatus status,  identity.Profile? profile,  String handle,  String displayName,  String bio,  HandleCheckStatus handleCheckStatus,  String handleCheckMessage,  List<String> handleSuggestions,  bool isSubmitting,  AppException? error,  Set<String> enabledFeatures,  Set<String> featuresNeedingUpdate,  int unreadNotificationCount,  int unreadConversationCount,  int pendingFollowRequestCount,  bool accountRestricted,  bool signInMethodsNeedReview,  bool signInMethodUnconfirmed,  bool refreshFailed,  bool refreshing,  bool flagsPending,  bool photoStepPending,  bool areaStepPending,  bool communitiesStepPending,  int flagsGeneration)  $default,) {final _that = this;
switch (_that) {
case _OnboardingState():
return $default(_that.status,_that.profile,_that.handle,_that.displayName,_that.bio,_that.handleCheckStatus,_that.handleCheckMessage,_that.handleSuggestions,_that.isSubmitting,_that.error,_that.enabledFeatures,_that.featuresNeedingUpdate,_that.unreadNotificationCount,_that.unreadConversationCount,_that.pendingFollowRequestCount,_that.accountRestricted,_that.signInMethodsNeedReview,_that.signInMethodUnconfirmed,_that.refreshFailed,_that.refreshing,_that.flagsPending,_that.photoStepPending,_that.areaStepPending,_that.communitiesStepPending,_that.flagsGeneration);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( OnboardingStatus status,  identity.Profile? profile,  String handle,  String displayName,  String bio,  HandleCheckStatus handleCheckStatus,  String handleCheckMessage,  List<String> handleSuggestions,  bool isSubmitting,  AppException? error,  Set<String> enabledFeatures,  Set<String> featuresNeedingUpdate,  int unreadNotificationCount,  int unreadConversationCount,  int pendingFollowRequestCount,  bool accountRestricted,  bool signInMethodsNeedReview,  bool signInMethodUnconfirmed,  bool refreshFailed,  bool refreshing,  bool flagsPending,  bool photoStepPending,  bool areaStepPending,  bool communitiesStepPending,  int flagsGeneration)?  $default,) {final _that = this;
switch (_that) {
case _OnboardingState() when $default != null:
return $default(_that.status,_that.profile,_that.handle,_that.displayName,_that.bio,_that.handleCheckStatus,_that.handleCheckMessage,_that.handleSuggestions,_that.isSubmitting,_that.error,_that.enabledFeatures,_that.featuresNeedingUpdate,_that.unreadNotificationCount,_that.unreadConversationCount,_that.pendingFollowRequestCount,_that.accountRestricted,_that.signInMethodsNeedReview,_that.signInMethodUnconfirmed,_that.refreshFailed,_that.refreshing,_that.flagsPending,_that.photoStepPending,_that.areaStepPending,_that.communitiesStepPending,_that.flagsGeneration);case _:
  return null;

}
}

}

/// @nodoc


class _OnboardingState extends OnboardingState {
  const _OnboardingState({this.status = OnboardingStatus.unknown, this.profile, this.handle = '', this.displayName = '', this.bio = '', this.handleCheckStatus = HandleCheckStatus.idle, this.handleCheckMessage = '',  List<String> handleSuggestions = const <String>[], this.isSubmitting = false, this.error,  Set<String> enabledFeatures = const <String>{},  Set<String> featuresNeedingUpdate = const <String>{}, this.unreadNotificationCount = 0, this.unreadConversationCount = 0, this.pendingFollowRequestCount = 0, this.accountRestricted = false, this.signInMethodsNeedReview = false, this.signInMethodUnconfirmed = false, this.refreshFailed = false, this.refreshing = false, this.flagsPending = false, this.photoStepPending = false, this.areaStepPending = false, this.communitiesStepPending = false, this.flagsGeneration = 0}): _handleSuggestions = handleSuggestions,_enabledFeatures = enabledFeatures,_featuresNeedingUpdate = featuresNeedingUpdate,super._();
  

@override@JsonKey() final  OnboardingStatus status;
@override final  identity.Profile? profile;
@override@JsonKey() final  String handle;
@override@JsonKey() final  String displayName;
@override@JsonKey() final  String bio;
@override@JsonKey() final  HandleCheckStatus handleCheckStatus;
@override@JsonKey() final  String handleCheckMessage;
 final  List<String> _handleSuggestions;
@override@JsonKey() List<String> get handleSuggestions {
  if (_handleSuggestions is EqualUnmodifiableListView) return _handleSuggestions;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_handleSuggestions);
}

@override@JsonKey() final  bool isSubmitting;
@override final  AppException? error;
 final  Set<String> _enabledFeatures;
@override@JsonKey() Set<String> get enabledFeatures {
  if (_enabledFeatures is EqualUnmodifiableSetView) return _enabledFeatures;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_enabledFeatures);
}

 final  Set<String> _featuresNeedingUpdate;
@override@JsonKey() Set<String> get featuresNeedingUpdate {
  if (_featuresNeedingUpdate is EqualUnmodifiableSetView) return _featuresNeedingUpdate;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableSetView(_featuresNeedingUpdate);
}

@override@JsonKey() final  int unreadNotificationCount;
@override@JsonKey() final  int unreadConversationCount;
@override@JsonKey() final  int pendingFollowRequestCount;
@override@JsonKey() final  bool accountRestricted;
@override@JsonKey() final  bool signInMethodsNeedReview;
@override@JsonKey() final  bool signInMethodUnconfirmed;
@override@JsonKey() final  bool refreshFailed;
@override@JsonKey() final  bool refreshing;
@override@JsonKey() final  bool flagsPending;
@override@JsonKey() final  bool photoStepPending;
@override@JsonKey() final  bool areaStepPending;
@override@JsonKey() final  bool communitiesStepPending;
@override@JsonKey() final  int flagsGeneration;

/// Create a copy of OnboardingState
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$OnboardingStateCopyWith<_OnboardingState> get copyWith => __$OnboardingStateCopyWithImpl<_OnboardingState>(this, _$identity);



@override
bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType&&other is _OnboardingState&&(identical(other.status, status) || other.status == status)&&(identical(other.profile, profile) || other.profile == profile)&&(identical(other.handle, handle) || other.handle == handle)&&(identical(other.displayName, displayName) || other.displayName == displayName)&&(identical(other.bio, bio) || other.bio == bio)&&(identical(other.handleCheckStatus, handleCheckStatus) || other.handleCheckStatus == handleCheckStatus)&&(identical(other.handleCheckMessage, handleCheckMessage) || other.handleCheckMessage == handleCheckMessage)&&const DeepCollectionEquality().equals(other.handleSuggestions, _handleSuggestions)&&(identical(other.isSubmitting, isSubmitting) || other.isSubmitting == isSubmitting)&&(identical(other.error, error) || other.error == error)&&const DeepCollectionEquality().equals(other.enabledFeatures, _enabledFeatures)&&const DeepCollectionEquality().equals(other.featuresNeedingUpdate, _featuresNeedingUpdate)&&(identical(other.unreadNotificationCount, unreadNotificationCount) || other.unreadNotificationCount == unreadNotificationCount)&&(identical(other.unreadConversationCount, unreadConversationCount) || other.unreadConversationCount == unreadConversationCount)&&(identical(other.pendingFollowRequestCount, pendingFollowRequestCount) || other.pendingFollowRequestCount == pendingFollowRequestCount)&&(identical(other.accountRestricted, accountRestricted) || other.accountRestricted == accountRestricted)&&(identical(other.signInMethodsNeedReview, signInMethodsNeedReview) || other.signInMethodsNeedReview == signInMethodsNeedReview)&&(identical(other.signInMethodUnconfirmed, signInMethodUnconfirmed) || other.signInMethodUnconfirmed == signInMethodUnconfirmed)&&(identical(other.refreshFailed, refreshFailed) || other.refreshFailed == refreshFailed)&&(identical(other.refreshing, refreshing) || other.refreshing == refreshing)&&(identical(other.flagsPending, flagsPending) || other.flagsPending == flagsPending)&&(identical(other.photoStepPending, photoStepPending) || other.photoStepPending == photoStepPending)&&(identical(other.areaStepPending, areaStepPending) || other.areaStepPending == areaStepPending)&&(identical(other.communitiesStepPending, communitiesStepPending) || other.communitiesStepPending == communitiesStepPending)&&(identical(other.flagsGeneration, flagsGeneration) || other.flagsGeneration == flagsGeneration));
}


@override
int get hashCode {
    return Object.hashAll([runtimeType,status,profile,handle,displayName,bio,handleCheckStatus,handleCheckMessage,const DeepCollectionEquality().hash(_handleSuggestions),isSubmitting,error,const DeepCollectionEquality().hash(_enabledFeatures),const DeepCollectionEquality().hash(_featuresNeedingUpdate),unreadNotificationCount,unreadConversationCount,pendingFollowRequestCount,accountRestricted,signInMethodsNeedReview,signInMethodUnconfirmed,refreshFailed,refreshing,flagsPending,photoStepPending,areaStepPending,communitiesStepPending,flagsGeneration]);
}

@override
String toString() {
    return 'OnboardingState(status: $status, profile: $profile, handle: $handle, displayName: $displayName, bio: $bio, handleCheckStatus: $handleCheckStatus, handleCheckMessage: $handleCheckMessage, handleSuggestions: $handleSuggestions, isSubmitting: $isSubmitting, error: $error, enabledFeatures: $enabledFeatures, featuresNeedingUpdate: $featuresNeedingUpdate, unreadNotificationCount: $unreadNotificationCount, unreadConversationCount: $unreadConversationCount, pendingFollowRequestCount: $pendingFollowRequestCount, accountRestricted: $accountRestricted, signInMethodsNeedReview: $signInMethodsNeedReview, signInMethodUnconfirmed: $signInMethodUnconfirmed, refreshFailed: $refreshFailed, refreshing: $refreshing, flagsPending: $flagsPending, photoStepPending: $photoStepPending, areaStepPending: $areaStepPending, communitiesStepPending: $communitiesStepPending, flagsGeneration: $flagsGeneration)';
}


}

/// @nodoc
abstract mixin class _$OnboardingStateCopyWith<$Res> implements $OnboardingStateCopyWith<$Res> {
  factory _$OnboardingStateCopyWith(_OnboardingState value, $Res Function(_OnboardingState) _then) = __$OnboardingStateCopyWithImpl;
@override @useResult
$Res call({
 OnboardingStatus status, identity.Profile? profile, String handle, String displayName, String bio, HandleCheckStatus handleCheckStatus, String handleCheckMessage, List<String> handleSuggestions, bool isSubmitting, AppException? error, Set<String> enabledFeatures, Set<String> featuresNeedingUpdate, int unreadNotificationCount, int unreadConversationCount, int pendingFollowRequestCount, bool accountRestricted, bool signInMethodsNeedReview, bool signInMethodUnconfirmed, bool refreshFailed, bool refreshing, bool flagsPending, bool photoStepPending, bool areaStepPending, bool communitiesStepPending, int flagsGeneration
});




}
/// @nodoc
class __$OnboardingStateCopyWithImpl<$Res>
    implements _$OnboardingStateCopyWith<$Res> {
  __$OnboardingStateCopyWithImpl(this._self, this._then);

  final _OnboardingState _self;
  final $Res Function(_OnboardingState) _then;

/// Create a copy of OnboardingState
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? status = null,Object? profile = freezed,Object? handle = null,Object? displayName = null,Object? bio = null,Object? handleCheckStatus = null,Object? handleCheckMessage = null,Object? handleSuggestions = null,Object? isSubmitting = null,Object? error = freezed,Object? enabledFeatures = null,Object? featuresNeedingUpdate = null,Object? unreadNotificationCount = null,Object? unreadConversationCount = null,Object? pendingFollowRequestCount = null,Object? accountRestricted = null,Object? signInMethodsNeedReview = null,Object? signInMethodUnconfirmed = null,Object? refreshFailed = null,Object? refreshing = null,Object? flagsPending = null,Object? photoStepPending = null,Object? areaStepPending = null,Object? communitiesStepPending = null,Object? flagsGeneration = null,}) {
  return _then(_OnboardingState(
status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as OnboardingStatus,profile: freezed == profile ? _self.profile : profile // ignore: cast_nullable_to_non_nullable
as identity.Profile?,handle: null == handle ? _self.handle : handle // ignore: cast_nullable_to_non_nullable
as String,displayName: null == displayName ? _self.displayName : displayName // ignore: cast_nullable_to_non_nullable
as String,bio: null == bio ? _self.bio : bio // ignore: cast_nullable_to_non_nullable
as String,handleCheckStatus: null == handleCheckStatus ? _self.handleCheckStatus : handleCheckStatus // ignore: cast_nullable_to_non_nullable
as HandleCheckStatus,handleCheckMessage: null == handleCheckMessage ? _self.handleCheckMessage : handleCheckMessage // ignore: cast_nullable_to_non_nullable
as String,handleSuggestions: null == handleSuggestions ? _self._handleSuggestions : handleSuggestions // ignore: cast_nullable_to_non_nullable
as List<String>,isSubmitting: null == isSubmitting ? _self.isSubmitting : isSubmitting // ignore: cast_nullable_to_non_nullable
as bool,error: freezed == error ? _self.error : error // ignore: cast_nullable_to_non_nullable
as AppException?,enabledFeatures: null == enabledFeatures ? _self._enabledFeatures : enabledFeatures // ignore: cast_nullable_to_non_nullable
as Set<String>,featuresNeedingUpdate: null == featuresNeedingUpdate ? _self._featuresNeedingUpdate : featuresNeedingUpdate // ignore: cast_nullable_to_non_nullable
as Set<String>,unreadNotificationCount: null == unreadNotificationCount ? _self.unreadNotificationCount : unreadNotificationCount // ignore: cast_nullable_to_non_nullable
as int,unreadConversationCount: null == unreadConversationCount ? _self.unreadConversationCount : unreadConversationCount // ignore: cast_nullable_to_non_nullable
as int,pendingFollowRequestCount: null == pendingFollowRequestCount ? _self.pendingFollowRequestCount : pendingFollowRequestCount // ignore: cast_nullable_to_non_nullable
as int,accountRestricted: null == accountRestricted ? _self.accountRestricted : accountRestricted // ignore: cast_nullable_to_non_nullable
as bool,signInMethodsNeedReview: null == signInMethodsNeedReview ? _self.signInMethodsNeedReview : signInMethodsNeedReview // ignore: cast_nullable_to_non_nullable
as bool,signInMethodUnconfirmed: null == signInMethodUnconfirmed ? _self.signInMethodUnconfirmed : signInMethodUnconfirmed // ignore: cast_nullable_to_non_nullable
as bool,refreshFailed: null == refreshFailed ? _self.refreshFailed : refreshFailed // ignore: cast_nullable_to_non_nullable
as bool,refreshing: null == refreshing ? _self.refreshing : refreshing // ignore: cast_nullable_to_non_nullable
as bool,flagsPending: null == flagsPending ? _self.flagsPending : flagsPending // ignore: cast_nullable_to_non_nullable
as bool,photoStepPending: null == photoStepPending ? _self.photoStepPending : photoStepPending // ignore: cast_nullable_to_non_nullable
as bool,areaStepPending: null == areaStepPending ? _self.areaStepPending : areaStepPending // ignore: cast_nullable_to_non_nullable
as bool,communitiesStepPending: null == communitiesStepPending ? _self.communitiesStepPending : communitiesStepPending // ignore: cast_nullable_to_non_nullable
as bool,flagsGeneration: null == flagsGeneration ? _self.flagsGeneration : flagsGeneration // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
