// Generated code - do not modify by hand

// ignore_for_file: no_leading_underscores_for_library_prefixes

import 'dart:core' as _i2;

import 'package:dio/dio.dart' as _i1;
import 'package:himo_api/src/model/app_outdated_problem.dart' as _i9;
import 'package:himo_api/src/model/login_request.dart' as _i5;
import 'package:himo_api/src/model/problem.dart' as _i8;
import 'package:himo_api/src/model/session.dart' as _i6;
import 'package:himo_api/src/response/api_v1_auth_login_post200_response.dart'
    as _i7;
import 'package:himo_api/src/response/too_many_requests.dart' as _i10;
import 'package:himo_api/src/response_wrapper/login_response.dart' as _i4;
import 'package:tonik_util/tonik_util.dart' as _i3;

class Login {
  Login(this._dio);

  final _i1.Dio _dio;

  _i2.Future<_i3.TonikResult<_i4.LoginResponse>> call({
    required _i5.LoginRequest body,
    _i1.CancelToken? cancelToken,
  }) async {
    late final _i2.Uri _$uri;
    late final _i2.Object? _$data;
    late final _i1.Options _$options;
    try {
      final _$baseUri = _i2.Uri.parse(_dio.options.baseUrl);
      final _$pathResult = _path();
      final _$newPath = _$baseUri.path.endsWith('/')
          ? '${_$baseUri.path.substring(0, _$baseUri.path.length - 1)}/${_$pathResult.join('/')}'
          : '${_$baseUri.path}/${_$pathResult.join('/')}';
      _$uri = _$baseUri.replace(path: _$newPath);
      _$data = _data(body: body);
      _$options = _options();
    } on _i2.Object catch (exception, stackTrace) {
      return _i3.TonikError(
        exception,
        stackTrace: stackTrace,
        type: _i3.TonikErrorType.encoding,
        response: null,
      );
    }

    final _i1.Response<_i2.List<_i2.int>> _$response;
    try {
      _$response = await _dio.requestUri<_i2.List<_i2.int>>(
        _$uri,
        data: _$data,
        options: _$options,
        cancelToken: cancelToken,
      );
    } on _i1.DioException catch (exception, stackTrace) {
      if (exception.type == _i1.DioExceptionType.cancel) {
        return _i3.TonikError(
          exception,
          stackTrace: stackTrace,
          type: _i3.TonikErrorType.cancelled,
          response: exception.response,
        );
      }
      return _i3.TonikError(
        exception,
        stackTrace: stackTrace,
        type: _i3.TonikErrorType.network,
        response: exception.response,
      );
    } on _i2.Object catch (exception, stackTrace) {
      return _i3.TonikError(
        exception,
        stackTrace: stackTrace,
        type: _i3.TonikErrorType.network,
        response: null,
      );
    }

    final _i4.LoginResponse _$parsedResponse;
    try {
      _$parsedResponse = _parseResponse(_$response);
    } on _i2.Object catch (exception, stackTrace) {
      return _i3.TonikError(
        exception,
        stackTrace: stackTrace,
        type: _i3.TonikErrorType.decoding,
        response: _$response,
      );
    }

    return _i3.TonikSuccess(_$parsedResponse, _$response);
  }

  _i2.List<_i2.String> _path() {
    return [r'api', r'v1', r'auth', r'login'];
  }

  _i2.Object? _data({required _i5.LoginRequest body}) {
    return body.toJson();
  }

  _i1.Options _options() {
    final _$headers = <_i2.String, _i2.dynamic>{};
    _$headers['Accept'] = r'application/json';
    return _i1.Options(
      method: 'POST',
      headers: _$headers,
      contentType: r'application/json',
      responseType: _i1.ResponseType.bytes,
      validateStatus: (_) => true,
    );
  }

  _i4.LoginResponse _parseResponse(_i1.Response<_i2.List<_i2.int>> response) {
    final _$mediaType = _i3.extractMediaType(
      response.headers.value('content-type'),
    );
    switch ((response.statusCode, _$mediaType)) {
      case (200, r'application/json'):
        final _$json = _i3.decodeResponseJson<_i2.Object?>(response.data);
        final _$body = _i6.Session.fromJson(_$json);
        return _i4.LoginResponse200(
          body: _i7.ApiV1AuthLoginPost200Response(
            body: _$body,
            setCookie: (response.headers[r'Set-Cookie']?.join(
              ',',
            )).decodeSimpleNullableString(context: r'Set-Cookie'),
          ),
        );
      case (400, r'application/problem+json'):
        final _$json = _i3.decodeResponseJson<_i2.Object?>(response.data);
        final _$body = _i8.Problem.fromJson(_$json);
        return _i4.LoginResponse400(body: _$body);
      case (401, r'application/problem+json'):
        final _$json = _i3.decodeResponseJson<_i2.Object?>(response.data);
        final _$body = _i8.Problem.fromJson(_$json);
        return _i4.LoginResponse401(body: _$body);
      case (426, r'application/problem+json'):
        final _$json = _i3.decodeResponseJson<_i2.Object?>(response.data);
        final _$body = _i9.AppOutdatedProblem.fromJson(_$json);
        return _i4.LoginResponse426(body: _$body);
      case (429, r'application/problem+json'):
        final _$json = _i3.decodeResponseJson<_i2.Object?>(response.data);
        final _$body = _i8.Problem.fromJson(_$json);
        return _i4.LoginResponse429(
          body: _i10.TooManyRequests(
            body: _$body,
            retryAfter: (response.headers[r'Retry-After']?.join(
              ',',
            )).decodeSimpleNullableInt(context: r'Retry-After'),
          ),
        );
      default:
        final _$content =
            response.headers.value('content-type') ?? 'not specified';
        final _$matched = _$mediaType ?? 'none';
        final _$status = response.statusCode;
        throw _i3.ResponseDecodingException(
          'Unexpected content type: ${_$content} (matched as: ${_$matched}) for status code: ${_$status}',
        );
    }
  }
}
