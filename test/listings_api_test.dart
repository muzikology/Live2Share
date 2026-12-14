import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:live2share/core/services/listings_api.dart';
import 'package:live2share/core/storage/token_store.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    last = options;
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final dio = ApiService.shared.dio;
  final original = dio.httpClientAdapter;

  setUp(() async {
    await TokenStore.instance.useBackend(MemoryTokenBackend());
  });

  tearDown(() => dio.httpClientAdapter = original);

  test('an authenticated 401 signs the user out', () async {
    await TokenStore.instance.save('t');
    dio.httpClientAdapter = _StubAdapter(401, {'message': 'expired'});

    await expectLater(ListingsApi.getMyListings(), throwsException);
    expect(TokenStore.instance.hasToken, isFalse);
  });

  test('requests carry the bearer token and surface server messages', () async {
    await TokenStore.instance.save('abc');
    final adapter = _StubAdapter(409, {'message': 'Already applied'});
    dio.httpClientAdapter = adapter;

    await expectLater(
      ListingsApi.createApplication(
        accommodationId: 1,
        applicantId: 2,
        message: 'hi',
        preferredMoveInDate: DateTime(2026, 1, 1),
        budgetRange: '1000-2000',
      ),
      throwsA(predicate((e) => e.toString().contains('Already applied'))),
    );
    expect(adapter.last?.headers['Authorization'], 'Bearer abc');
    expect(TokenStore.instance.hasToken, isTrue);
  });
}
