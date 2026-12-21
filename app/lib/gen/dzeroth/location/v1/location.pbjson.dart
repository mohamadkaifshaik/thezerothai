// This is a generated file - do not edit.
//
// Generated from dzeroth/location/v1/location.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pbjson.dart'
    as $0;

@$core.Deprecated('Use areaKindDescriptor instead')
const AreaKind$json = {
  '1': 'AreaKind',
  '2': [
    {'1': 'AREA_KIND_UNSPECIFIED', '2': 0},
    {'1': 'AREA_KIND_AREA', '2': 1},
    {'1': 'AREA_KIND_CITY', '2': 2},
  ],
};

/// Descriptor for `AreaKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List areaKindDescriptor = $convert.base64Decode(
    'CghBcmVhS2luZBIZChVBUkVBX0tJTkRfVU5TUEVDSUZJRUQQABISCg5BUkVBX0tJTkRfQVJFQR'
    'ABEhIKDkFSRUFfS0lORF9DSVRZEAI=');

@$core.Deprecated('Use locationPurposeDescriptor instead')
const LocationPurpose$json = {
  '1': 'LocationPurpose',
  '2': [
    {'1': 'LOCATION_PURPOSE_UNSPECIFIED', '2': 0},
    {'1': 'LOCATION_PURPOSE_PLANS_NEARBY', '2': 1},
  ],
};

/// Descriptor for `LocationPurpose`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List locationPurposeDescriptor = $convert.base64Decode(
    'Cg9Mb2NhdGlvblB1cnBvc2USIAocTE9DQVRJT05fUFVSUE9TRV9VTlNQRUNJRklFRBAAEiEKHU'
    'xPQ0FUSU9OX1BVUlBPU0VfUExBTlNfTkVBUkJZEAE=');

@$core.Deprecated('Use locationConsentActionDescriptor instead')
const LocationConsentAction$json = {
  '1': 'LocationConsentAction',
  '2': [
    {'1': 'LOCATION_CONSENT_ACTION_UNSPECIFIED', '2': 0},
    {'1': 'LOCATION_CONSENT_ACTION_GRANTED', '2': 1},
    {'1': 'LOCATION_CONSENT_ACTION_WITHDRAWN', '2': 2},
  ],
};

/// Descriptor for `LocationConsentAction`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List locationConsentActionDescriptor = $convert.base64Decode(
    'ChVMb2NhdGlvbkNvbnNlbnRBY3Rpb24SJwojTE9DQVRJT05fQ09OU0VOVF9BQ1RJT05fVU5TUE'
    'VDSUZJRUQQABIjCh9MT0NBVElPTl9DT05TRU5UX0FDVElPTl9HUkFOVEVEEAESJQohTE9DQVRJ'
    'T05fQ09OU0VOVF9BQ1RJT05fV0lUSERSQVdOEAI=');

@$core.Deprecated('Use locationRefDescriptor instead')
const LocationRef$json = {
  '1': 'LocationRef',
  '2': [
    {'1': 'country_id', '3': 1, '4': 1, '5': 9, '10': 'countryId'},
    {'1': 'region_id', '3': 2, '4': 1, '5': 9, '10': 'regionId'},
    {'1': 'city_id', '3': 3, '4': 1, '5': 9, '10': 'cityId'},
    {'1': 'area_id', '3': 4, '4': 1, '5': 9, '10': 'areaId'},
    {'1': 'dataset_version', '3': 5, '4': 1, '5': 3, '10': 'datasetVersion'},
  ],
};

/// Descriptor for `LocationRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List locationRefDescriptor = $convert.base64Decode(
    'CgtMb2NhdGlvblJlZhIdCgpjb3VudHJ5X2lkGAEgASgJUgljb3VudHJ5SWQSGwoJcmVnaW9uX2'
    'lkGAIgASgJUghyZWdpb25JZBIXCgdjaXR5X2lkGAMgASgJUgZjaXR5SWQSFwoHYXJlYV9pZBgE'
    'IAEoCVIGYXJlYUlkEicKD2RhdGFzZXRfdmVyc2lvbhgFIAEoA1IOZGF0YXNldFZlcnNpb24=');

@$core.Deprecated('Use locationEntryDescriptor instead')
const LocationEntry$json = {
  '1': 'LocationEntry',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationRef',
      '10': 'ref'
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'slug', '3': 3, '4': 1, '5': 9, '10': 'slug'},
    {'1': 'iso3', '3': 4, '4': 1, '5': 9, '10': 'iso3'},
    {'1': 'timezone', '3': 5, '4': 1, '5': 9, '10': 'timezone'},
    {'1': 'aliases', '3': 6, '4': 3, '5': 9, '10': 'aliases'},
    {'1': 'city_name', '3': 7, '4': 1, '5': 9, '10': 'cityName'},
  ],
};

/// Descriptor for `LocationEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List locationEntryDescriptor = $convert.base64Decode(
    'Cg1Mb2NhdGlvbkVudHJ5EjIKA3JlZhgBIAEoCzIgLmR6ZXJvdGgubG9jYXRpb24udjEuTG9jYX'
    'Rpb25SZWZSA3JlZhISCgRuYW1lGAIgASgJUgRuYW1lEhIKBHNsdWcYAyABKAlSBHNsdWcSEgoE'
    'aXNvMxgEIAEoCVIEaXNvMxIaCgh0aW1lem9uZRgFIAEoCVIIdGltZXpvbmUSGAoHYWxpYXNlcx'
    'gGIAMoCVIHYWxpYXNlcxIbCgljaXR5X25hbWUYByABKAlSCGNpdHlOYW1l');

@$core.Deprecated('Use searchLocationsRequestDescriptor instead')
const SearchLocationsRequest$json = {
  '1': 'SearchLocationsRequest',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {'1': 'region_id', '3': 2, '4': 1, '5': 9, '10': 'regionId'},
    {'1': 'limit', '3': 3, '4': 1, '5': 5, '10': 'limit'},
    {'1': 'page_token', '3': 4, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `SearchLocationsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchLocationsRequestDescriptor = $convert.base64Decode(
    'ChZTZWFyY2hMb2NhdGlvbnNSZXF1ZXN0EhQKBXF1ZXJ5GAEgASgJUgVxdWVyeRIbCglyZWdpb2'
    '5faWQYAiABKAlSCHJlZ2lvbklkEhQKBWxpbWl0GAMgASgFUgVsaW1pdBIdCgpwYWdlX3Rva2Vu'
    'GAQgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use searchLocationsResponseDescriptor instead')
const SearchLocationsResponse$json = {
  '1': 'SearchLocationsResponse',
  '2': [
    {
      '1': 'locations',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationEntry',
      '10': 'locations'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `SearchLocationsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchLocationsResponseDescriptor = $convert.base64Decode(
    'ChdTZWFyY2hMb2NhdGlvbnNSZXNwb25zZRJACglsb2NhdGlvbnMYASADKAsyIi5kemVyb3RoLm'
    'xvY2F0aW9uLnYxLkxvY2F0aW9uRW50cnlSCWxvY2F0aW9ucxImCg9uZXh0X3BhZ2VfdG9rZW4Y'
    'AiABKAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use resolveLocationRequestDescriptor instead')
const ResolveLocationRequest$json = {
  '1': 'ResolveLocationRequest',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `ResolveLocationRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resolveLocationRequestDescriptor = $convert
    .base64Decode('ChZSZXNvbHZlTG9jYXRpb25SZXF1ZXN0Eg4KAmlkGAEgASgJUgJpZA==');

@$core.Deprecated('Use resolveLocationResponseDescriptor instead')
const ResolveLocationResponse$json = {
  '1': 'ResolveLocationResponse',
  '2': [
    {
      '1': 'location',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationEntry',
      '10': 'location'
    },
  ],
};

/// Descriptor for `ResolveLocationResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resolveLocationResponseDescriptor =
    $convert.base64Decode(
        'ChdSZXNvbHZlTG9jYXRpb25SZXNwb25zZRI+Cghsb2NhdGlvbhgBIAEoCzIiLmR6ZXJvdGgubG'
        '9jYXRpb24udjEuTG9jYXRpb25FbnRyeVIIbG9jYXRpb24=');

@$core.Deprecated('Use listCountriesRequestDescriptor instead')
const ListCountriesRequest$json = {
  '1': 'ListCountriesRequest',
};

/// Descriptor for `ListCountriesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCountriesRequestDescriptor =
    $convert.base64Decode('ChRMaXN0Q291bnRyaWVzUmVxdWVzdA==');

@$core.Deprecated('Use listCountriesResponseDescriptor instead')
const ListCountriesResponse$json = {
  '1': 'ListCountriesResponse',
  '2': [
    {
      '1': 'locations',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationEntry',
      '10': 'locations'
    },
  ],
};

/// Descriptor for `ListCountriesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCountriesResponseDescriptor = $convert.base64Decode(
    'ChVMaXN0Q291bnRyaWVzUmVzcG9uc2USQAoJbG9jYXRpb25zGAEgAygLMiIuZHplcm90aC5sb2'
    'NhdGlvbi52MS5Mb2NhdGlvbkVudHJ5Uglsb2NhdGlvbnM=');

@$core.Deprecated('Use listRegionsRequestDescriptor instead')
const ListRegionsRequest$json = {
  '1': 'ListRegionsRequest',
  '2': [
    {'1': 'country_id', '3': 1, '4': 1, '5': 9, '10': 'countryId'},
  ],
};

/// Descriptor for `ListRegionsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listRegionsRequestDescriptor =
    $convert.base64Decode(
        'ChJMaXN0UmVnaW9uc1JlcXVlc3QSHQoKY291bnRyeV9pZBgBIAEoCVIJY291bnRyeUlk');

@$core.Deprecated('Use listRegionsResponseDescriptor instead')
const ListRegionsResponse$json = {
  '1': 'ListRegionsResponse',
  '2': [
    {
      '1': 'locations',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationEntry',
      '10': 'locations'
    },
  ],
};

/// Descriptor for `ListRegionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listRegionsResponseDescriptor = $convert.base64Decode(
    'ChNMaXN0UmVnaW9uc1Jlc3BvbnNlEkAKCWxvY2F0aW9ucxgBIAMoCzIiLmR6ZXJvdGgubG9jYX'
    'Rpb24udjEuTG9jYXRpb25FbnRyeVIJbG9jYXRpb25z');

@$core.Deprecated('Use listCitiesRequestDescriptor instead')
const ListCitiesRequest$json = {
  '1': 'ListCitiesRequest',
  '2': [
    {'1': 'region_id', '3': 1, '4': 1, '5': 9, '10': 'regionId'},
    {'1': 'limit', '3': 2, '4': 1, '5': 5, '10': 'limit'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListCitiesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCitiesRequestDescriptor = $convert.base64Decode(
    'ChFMaXN0Q2l0aWVzUmVxdWVzdBIbCglyZWdpb25faWQYASABKAlSCHJlZ2lvbklkEhQKBWxpbW'
    'l0GAIgASgFUgVsaW1pdBIdCgpwYWdlX3Rva2VuGAMgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use listCitiesResponseDescriptor instead')
const ListCitiesResponse$json = {
  '1': 'ListCitiesResponse',
  '2': [
    {
      '1': 'locations',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationEntry',
      '10': 'locations'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListCitiesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listCitiesResponseDescriptor = $convert.base64Decode(
    'ChJMaXN0Q2l0aWVzUmVzcG9uc2USQAoJbG9jYXRpb25zGAEgAygLMiIuZHplcm90aC5sb2NhdG'
    'lvbi52MS5Mb2NhdGlvbkVudHJ5Uglsb2NhdGlvbnMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJ'
    'Ug1uZXh0UGFnZVRva2Vu');

@$core.Deprecated('Use areaDescriptor instead')
const Area$json = {
  '1': 'Area',
  '2': [
    {'1': 'area_id', '3': 1, '4': 1, '5': 9, '10': 'areaId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'kind',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.location.v1.AreaKind',
      '10': 'kind'
    },
    {'1': 'city_id', '3': 4, '4': 1, '5': 9, '10': 'cityId'},
    {'1': 'city_name', '3': 5, '4': 1, '5': 9, '10': 'cityName'},
    {'1': 'aliases', '3': 6, '4': 3, '5': 9, '10': 'aliases'},
    {'1': 'neighbour_ids', '3': 7, '4': 3, '5': 9, '10': 'neighbourIds'},
    {'1': 'retired', '3': 8, '4': 1, '5': 8, '10': 'retired'},
  ],
};

/// Descriptor for `Area`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List areaDescriptor = $convert.base64Decode(
    'CgRBcmVhEhcKB2FyZWFfaWQYASABKAlSBmFyZWFJZBISCgRuYW1lGAIgASgJUgRuYW1lEjEKBG'
    'tpbmQYAyABKA4yHS5kemVyb3RoLmxvY2F0aW9uLnYxLkFyZWFLaW5kUgRraW5kEhcKB2NpdHlf'
    'aWQYBCABKAlSBmNpdHlJZBIbCgljaXR5X25hbWUYBSABKAlSCGNpdHlOYW1lEhgKB2FsaWFzZX'
    'MYBiADKAlSB2FsaWFzZXMSIwoNbmVpZ2hib3VyX2lkcxgHIAMoCVIMbmVpZ2hib3VySWRzEhgK'
    'B3JldGlyZWQYCCABKAhSB3JldGlyZWQ=');

@$core.Deprecated('Use areaSummaryDescriptor instead')
const AreaSummary$json = {
  '1': 'AreaSummary',
  '2': [
    {'1': 'area_id', '3': 1, '4': 1, '5': 9, '10': 'areaId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'kind',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.location.v1.AreaKind',
      '10': 'kind'
    },
    {'1': 'city_id', '3': 4, '4': 1, '5': 9, '10': 'cityId'},
    {'1': 'city_name', '3': 5, '4': 1, '5': 9, '10': 'cityName'},
  ],
};

/// Descriptor for `AreaSummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List areaSummaryDescriptor = $convert.base64Decode(
    'CgtBcmVhU3VtbWFyeRIXCgdhcmVhX2lkGAEgASgJUgZhcmVhSWQSEgoEbmFtZRgCIAEoCVIEbm'
    'FtZRIxCgRraW5kGAMgASgOMh0uZHplcm90aC5sb2NhdGlvbi52MS5BcmVhS2luZFIEa2luZBIX'
    'CgdjaXR5X2lkGAQgASgJUgZjaXR5SWQSGwoJY2l0eV9uYW1lGAUgASgJUghjaXR5TmFtZQ==');

@$core.Deprecated('Use consentStateDescriptor instead')
const ConsentState$json = {
  '1': 'ConsentState',
  '2': [
    {
      '1': 'action',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.location.v1.LocationConsentAction',
      '10': 'action'
    },
    {
      '1': 'purpose',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.location.v1.LocationPurpose',
      '10': 'purpose'
    },
    {'1': 'copy_version', '3': 3, '4': 1, '5': 5, '10': 'copyVersion'},
    {
      '1': 'at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'at'
    },
    {
      '1': 'adult_confirmed_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'adultConfirmedAt'
    },
  ],
};

/// Descriptor for `ConsentState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List consentStateDescriptor = $convert.base64Decode(
    'CgxDb25zZW50U3RhdGUSQgoGYWN0aW9uGAEgASgOMiouZHplcm90aC5sb2NhdGlvbi52MS5Mb2'
    'NhdGlvbkNvbnNlbnRBY3Rpb25SBmFjdGlvbhI+CgdwdXJwb3NlGAIgASgOMiQuZHplcm90aC5s'
    'b2NhdGlvbi52MS5Mb2NhdGlvblB1cnBvc2VSB3B1cnBvc2USIQoMY29weV92ZXJzaW9uGAMgAS'
    'gFUgtjb3B5VmVyc2lvbhIqCgJhdBgEIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBS'
    'AmF0EkgKEmFkdWx0X2NvbmZpcm1lZF9hdBgFIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3'
    'RhbXBSEGFkdWx0Q29uZmlybWVkQXQ=');

@$core.Deprecated('Use consentGrantDescriptor instead')
const ConsentGrant$json = {
  '1': 'ConsentGrant',
  '2': [
    {'1': 'copy_version', '3': 1, '4': 1, '5': 5, '10': 'copyVersion'},
    {'1': 'adult_confirmed', '3': 2, '4': 1, '5': 8, '10': 'adultConfirmed'},
  ],
};

/// Descriptor for `ConsentGrant`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List consentGrantDescriptor = $convert.base64Decode(
    'CgxDb25zZW50R3JhbnQSIQoMY29weV92ZXJzaW9uGAEgASgFUgtjb3B5VmVyc2lvbhInCg9hZH'
    'VsdF9jb25maXJtZWQYAiABKAhSDmFkdWx0Q29uZmlybWVk');

@$core.Deprecated('Use locationSettingsDescriptor instead')
const LocationSettings$json = {
  '1': 'LocationSettings',
  '2': [
    {
      '1': 'area',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.AreaSummary',
      '10': 'area'
    },
    {
      '1': 'consent',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.ConsentState',
      '10': 'consent'
    },
    {
      '1': 'required_copy_version',
      '3': 3,
      '4': 1,
      '5': 5,
      '10': 'requiredCopyVersion'
    },
    {
      '1': 'current_copy_version',
      '3': 4,
      '4': 1,
      '5': 5,
      '10': 'currentCopyVersion'
    },
  ],
};

/// Descriptor for `LocationSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List locationSettingsDescriptor = $convert.base64Decode(
    'ChBMb2NhdGlvblNldHRpbmdzEjQKBGFyZWEYASABKAsyIC5kemVyb3RoLmxvY2F0aW9uLnYxLk'
    'FyZWFTdW1tYXJ5UgRhcmVhEjsKB2NvbnNlbnQYAiABKAsyIS5kemVyb3RoLmxvY2F0aW9uLnYx'
    'LkNvbnNlbnRTdGF0ZVIHY29uc2VudBIyChVyZXF1aXJlZF9jb3B5X3ZlcnNpb24YAyABKAVSE3'
    'JlcXVpcmVkQ29weVZlcnNpb24SMAoUY3VycmVudF9jb3B5X3ZlcnNpb24YBCABKAVSEmN1cnJl'
    'bnRDb3B5VmVyc2lvbg==');

@$core.Deprecated('Use getLocationSettingsRequestDescriptor instead')
const GetLocationSettingsRequest$json = {
  '1': 'GetLocationSettingsRequest',
};

/// Descriptor for `GetLocationSettingsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getLocationSettingsRequestDescriptor =
    $convert.base64Decode('ChpHZXRMb2NhdGlvblNldHRpbmdzUmVxdWVzdA==');

@$core.Deprecated('Use getLocationSettingsResponseDescriptor instead')
const GetLocationSettingsResponse$json = {
  '1': 'GetLocationSettingsResponse',
  '2': [
    {
      '1': 'settings',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationSettings',
      '10': 'settings'
    },
  ],
};

/// Descriptor for `GetLocationSettingsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getLocationSettingsResponseDescriptor =
    $convert.base64Decode(
        'ChtHZXRMb2NhdGlvblNldHRpbmdzUmVzcG9uc2USQQoIc2V0dGluZ3MYASABKAsyJS5kemVyb3'
        'RoLmxvY2F0aW9uLnYxLkxvY2F0aW9uU2V0dGluZ3NSCHNldHRpbmdz');

@$core.Deprecated('Use setAreaRequestDescriptor instead')
const SetAreaRequest$json = {
  '1': 'SetAreaRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'area_id', '3': 2, '4': 1, '5': 9, '10': 'areaId'},
    {
      '1': 'consent',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.ConsentGrant',
      '10': 'consent'
    },
  ],
};

/// Descriptor for `SetAreaRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setAreaRequestDescriptor = $convert.base64Decode(
    'Cg5TZXRBcmVhUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3RlbmN5S2'
    'V5EhcKB2FyZWFfaWQYAiABKAlSBmFyZWFJZBI7Cgdjb25zZW50GAMgASgLMiEuZHplcm90aC5s'
    'b2NhdGlvbi52MS5Db25zZW50R3JhbnRSB2NvbnNlbnQ=');

@$core.Deprecated('Use setAreaResponseDescriptor instead')
const SetAreaResponse$json = {
  '1': 'SetAreaResponse',
  '2': [
    {
      '1': 'settings',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationSettings',
      '10': 'settings'
    },
  ],
};

/// Descriptor for `SetAreaResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setAreaResponseDescriptor = $convert.base64Decode(
    'Cg9TZXRBcmVhUmVzcG9uc2USQQoIc2V0dGluZ3MYASABKAsyJS5kemVyb3RoLmxvY2F0aW9uLn'
    'YxLkxvY2F0aW9uU2V0dGluZ3NSCHNldHRpbmdz');

@$core.Deprecated('Use clearAreaRequestDescriptor instead')
const ClearAreaRequest$json = {
  '1': 'ClearAreaRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
  ],
};

/// Descriptor for `ClearAreaRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List clearAreaRequestDescriptor = $convert.base64Decode(
    'ChBDbGVhckFyZWFSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbXBvdGVuY3'
    'lLZXk=');

@$core.Deprecated('Use clearAreaResponseDescriptor instead')
const ClearAreaResponse$json = {
  '1': 'ClearAreaResponse',
  '2': [
    {
      '1': 'settings',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.location.v1.LocationSettings',
      '10': 'settings'
    },
  ],
};

/// Descriptor for `ClearAreaResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List clearAreaResponseDescriptor = $convert.base64Decode(
    'ChFDbGVhckFyZWFSZXNwb25zZRJBCghzZXR0aW5ncxgBIAEoCzIlLmR6ZXJvdGgubG9jYXRpb2'
    '4udjEuTG9jYXRpb25TZXR0aW5nc1IIc2V0dGluZ3M=');

@$core.Deprecated('Use listAreasRequestDescriptor instead')
const ListAreasRequest$json = {
  '1': 'ListAreasRequest',
  '2': [
    {'1': 'limit', '3': 1, '4': 1, '5': 5, '10': 'limit'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'known_version', '3': 3, '4': 1, '5': 3, '10': 'knownVersion'},
  ],
};

/// Descriptor for `ListAreasRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listAreasRequestDescriptor = $convert.base64Decode(
    'ChBMaXN0QXJlYXNSZXF1ZXN0EhQKBWxpbWl0GAEgASgFUgVsaW1pdBIdCgpwYWdlX3Rva2VuGA'
    'IgASgJUglwYWdlVG9rZW4SIwoNa25vd25fdmVyc2lvbhgDIAEoA1IMa25vd25WZXJzaW9u');

@$core.Deprecated('Use listAreasResponseDescriptor instead')
const ListAreasResponse$json = {
  '1': 'ListAreasResponse',
  '2': [
    {
      '1': 'areas',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.location.v1.Area',
      '10': 'areas'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {'1': 'version', '3': 3, '4': 1, '5': 3, '10': 'version'},
    {'1': 'not_modified', '3': 4, '4': 1, '5': 8, '10': 'notModified'},
  ],
};

/// Descriptor for `ListAreasResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listAreasResponseDescriptor = $convert.base64Decode(
    'ChFMaXN0QXJlYXNSZXNwb25zZRIvCgVhcmVhcxgBIAMoCzIZLmR6ZXJvdGgubG9jYXRpb24udj'
    'EuQXJlYVIFYXJlYXMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0UGFnZVRva2VuEhgK'
    'B3ZlcnNpb24YAyABKANSB3ZlcnNpb24SIQoMbm90X21vZGlmaWVkGAQgASgIUgtub3RNb2RpZm'
    'llZA==');

const $core.Map<$core.String, $core.dynamic> LocationServiceBase$json = {
  '1': 'LocationService',
  '2': [
    {
      '1': 'GetLocationSettings',
      '2': '.dzeroth.location.v1.GetLocationSettingsRequest',
      '3': '.dzeroth.location.v1.GetLocationSettingsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SetArea',
      '2': '.dzeroth.location.v1.SetAreaRequest',
      '3': '.dzeroth.location.v1.SetAreaResponse'
    },
    {
      '1': 'ClearArea',
      '2': '.dzeroth.location.v1.ClearAreaRequest',
      '3': '.dzeroth.location.v1.ClearAreaResponse'
    },
    {
      '1': 'ListAreas',
      '2': '.dzeroth.location.v1.ListAreasRequest',
      '3': '.dzeroth.location.v1.ListAreasResponse',
      '4': {'34': 1},
    },
    {
      '1': 'SearchLocations',
      '2': '.dzeroth.location.v1.SearchLocationsRequest',
      '3': '.dzeroth.location.v1.SearchLocationsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ResolveLocation',
      '2': '.dzeroth.location.v1.ResolveLocationRequest',
      '3': '.dzeroth.location.v1.ResolveLocationResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListCountries',
      '2': '.dzeroth.location.v1.ListCountriesRequest',
      '3': '.dzeroth.location.v1.ListCountriesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListRegions',
      '2': '.dzeroth.location.v1.ListRegionsRequest',
      '3': '.dzeroth.location.v1.ListRegionsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListCities',
      '2': '.dzeroth.location.v1.ListCitiesRequest',
      '3': '.dzeroth.location.v1.ListCitiesResponse',
      '4': {'34': 1},
    },
  ],
};

@$core.Deprecated('Use locationServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    LocationServiceBase$messageJson = {
  '.dzeroth.location.v1.GetLocationSettingsRequest':
      GetLocationSettingsRequest$json,
  '.dzeroth.location.v1.GetLocationSettingsResponse':
      GetLocationSettingsResponse$json,
  '.dzeroth.location.v1.LocationSettings': LocationSettings$json,
  '.dzeroth.location.v1.AreaSummary': AreaSummary$json,
  '.dzeroth.location.v1.ConsentState': ConsentState$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.location.v1.SetAreaRequest': SetAreaRequest$json,
  '.dzeroth.location.v1.ConsentGrant': ConsentGrant$json,
  '.dzeroth.location.v1.SetAreaResponse': SetAreaResponse$json,
  '.dzeroth.location.v1.ClearAreaRequest': ClearAreaRequest$json,
  '.dzeroth.location.v1.ClearAreaResponse': ClearAreaResponse$json,
  '.dzeroth.location.v1.ListAreasRequest': ListAreasRequest$json,
  '.dzeroth.location.v1.ListAreasResponse': ListAreasResponse$json,
  '.dzeroth.location.v1.Area': Area$json,
  '.dzeroth.location.v1.SearchLocationsRequest': SearchLocationsRequest$json,
  '.dzeroth.location.v1.SearchLocationsResponse': SearchLocationsResponse$json,
  '.dzeroth.location.v1.LocationEntry': LocationEntry$json,
  '.dzeroth.location.v1.LocationRef': LocationRef$json,
  '.dzeroth.location.v1.ResolveLocationRequest': ResolveLocationRequest$json,
  '.dzeroth.location.v1.ResolveLocationResponse': ResolveLocationResponse$json,
  '.dzeroth.location.v1.ListCountriesRequest': ListCountriesRequest$json,
  '.dzeroth.location.v1.ListCountriesResponse': ListCountriesResponse$json,
  '.dzeroth.location.v1.ListRegionsRequest': ListRegionsRequest$json,
  '.dzeroth.location.v1.ListRegionsResponse': ListRegionsResponse$json,
  '.dzeroth.location.v1.ListCitiesRequest': ListCitiesRequest$json,
  '.dzeroth.location.v1.ListCitiesResponse': ListCitiesResponse$json,
};

/// Descriptor for `LocationService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List locationServiceDescriptor = $convert.base64Decode(
    'Cg9Mb2NhdGlvblNlcnZpY2USfQoTR2V0TG9jYXRpb25TZXR0aW5ncxIvLmR6ZXJvdGgubG9jYX'
    'Rpb24udjEuR2V0TG9jYXRpb25TZXR0aW5nc1JlcXVlc3QaMC5kemVyb3RoLmxvY2F0aW9uLnYx'
    'LkdldExvY2F0aW9uU2V0dGluZ3NSZXNwb25zZSIDkAIBElQKB1NldEFyZWESIy5kemVyb3RoLm'
    'xvY2F0aW9uLnYxLlNldEFyZWFSZXF1ZXN0GiQuZHplcm90aC5sb2NhdGlvbi52MS5TZXRBcmVh'
    'UmVzcG9uc2USWgoJQ2xlYXJBcmVhEiUuZHplcm90aC5sb2NhdGlvbi52MS5DbGVhckFyZWFSZX'
    'F1ZXN0GiYuZHplcm90aC5sb2NhdGlvbi52MS5DbGVhckFyZWFSZXNwb25zZRJfCglMaXN0QXJl'
    'YXMSJS5kemVyb3RoLmxvY2F0aW9uLnYxLkxpc3RBcmVhc1JlcXVlc3QaJi5kemVyb3RoLmxvY2'
    'F0aW9uLnYxLkxpc3RBcmVhc1Jlc3BvbnNlIgOQAgEScQoPU2VhcmNoTG9jYXRpb25zEisuZHpl'
    'cm90aC5sb2NhdGlvbi52MS5TZWFyY2hMb2NhdGlvbnNSZXF1ZXN0GiwuZHplcm90aC5sb2NhdG'
    'lvbi52MS5TZWFyY2hMb2NhdGlvbnNSZXNwb25zZSIDkAIBEnEKD1Jlc29sdmVMb2NhdGlvbhIr'
    'LmR6ZXJvdGgubG9jYXRpb24udjEuUmVzb2x2ZUxvY2F0aW9uUmVxdWVzdBosLmR6ZXJvdGgubG'
    '9jYXRpb24udjEuUmVzb2x2ZUxvY2F0aW9uUmVzcG9uc2UiA5ACARJrCg1MaXN0Q291bnRyaWVz'
    'EikuZHplcm90aC5sb2NhdGlvbi52MS5MaXN0Q291bnRyaWVzUmVxdWVzdBoqLmR6ZXJvdGgubG'
    '9jYXRpb24udjEuTGlzdENvdW50cmllc1Jlc3BvbnNlIgOQAgESZQoLTGlzdFJlZ2lvbnMSJy5k'
    'emVyb3RoLmxvY2F0aW9uLnYxLkxpc3RSZWdpb25zUmVxdWVzdBooLmR6ZXJvdGgubG9jYXRpb2'
    '4udjEuTGlzdFJlZ2lvbnNSZXNwb25zZSIDkAIBEmIKCkxpc3RDaXRpZXMSJi5kemVyb3RoLmxv'
    'Y2F0aW9uLnYxLkxpc3RDaXRpZXNSZXF1ZXN0GicuZHplcm90aC5sb2NhdGlvbi52MS5MaXN0Q2'
    'l0aWVzUmVzcG9uc2UiA5ACAQ==');
