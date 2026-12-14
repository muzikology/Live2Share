import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live2share/core/models/application.dart';
import 'package:live2share/core/services/dio_api_service.dart';
import 'package:live2share/core/storage/token_store.dart';
import 'package:live2share/core/theme/app_theme.dart';
import 'package:live2share/features/applications/presentation/pages/applications_page.dart';
import 'package:live2share/features/applications/presentation/pages/listing_applications_page.dart';
import 'package:live2share/features/applications/presentation/widgets/application_status_chip.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final (int, Object) Function(RequestOptions) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final (status, body) = handler(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _application(int id, String status, {Object? extra}) => {
      'id': id,
      'accommodationId': 7,
      'applicantId': 3,
      'message': 'I would love this room',
      'preferredMoveInDate': '2026-03-01T00:00:00.000Z',
      'budgetRange': 'R3000-R4000',
      'status': status,
      'createdAt': '2026-01-01T10:00:00.000Z',
      'rejectionReason': null,
      ...?(extra as Map<String, dynamic>?),
    };

void main() {
  final dio = ApiService.shared.dio;
  final original = dio.httpClientAdapter;

  setUp(() async {
    await TokenStore.instance.useBackend(MemoryTokenBackend());
    await TokenStore.instance.save('tok');
  });
  tearDown(() => dio.httpClientAdapter = original);

  testWidgets('application status labels remain readable in both themes',
      (tester) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Wrap(children: [
            for (final status in ApplicationStatus.values)
              ApplicationStatusChip(status: status),
          ]),
        ),
      ));
      await tester.pumpAndSettle();

      for (final chip in tester.widgetList<Chip>(find.byType(Chip))) {
        final label = chip.label as Text;
        final ink = label.style!.color!.computeLuminance();
        final paper = chip.backgroundColor!.computeLuminance();
        final contrast = ink > paper
            ? (ink + 0.05) / (paper + 0.05)
            : (paper + 0.05) / (ink + 0.05);
        expect(contrast, greaterThanOrEqualTo(4.5),
            reason: '${label.data} in ${theme.brightness.name} mode');
      }
    }
  });

  testWidgets('applicant sees status and can cancel an active application',
      (tester) async {
    var status = 'pending';
    final adapter = _Adapter((o) {
      if (o.method == 'PATCH') {
        status = 'cancelled';
        return (200, _application(1, status));
      }
      return (
        200,
        [
          _application(1, status, extra: {
            'accommodation': {
              'id': 7,
              'title': 'Sunny room in Braamfontein',
              'area': 'Braamfontein',
              'city': 'Johannesburg',
              'monthlyRent': '3500.00',
              'images': <String>[],
            },
          }),
        ]
      );
    });
    dio.httpClientAdapter = adapter;

    await tester.pumpWidget(const MaterialApp(home: ApplicationsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Sunny room in Braamfontein'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);

    await tester.tap(find.text('Cancel application'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel application').last);
    await tester.pumpAndSettle();

    final patch = adapter.requests.firstWhere((r) => r.method == 'PATCH');
    expect(patch.path, '/applications/1/status');
    expect(patch.data, {'status': 'cancelled'});
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Cancel application'), findsNothing);
  });

  testWidgets('landlord approves a pending application', (tester) async {
    var status = 'pending';
    final adapter = _Adapter((o) {
      if (o.method == 'PATCH') {
        status = 'approved';
        return (200, _application(5, status));
      }
      return (
        200,
        [
          _application(5, status, extra: {
            'applicant': {
              'id': 3,
              'firstName': 'Thandi',
              'lastName': 'Mokoena',
              'university': 'Wits',
              'createdAt': '2025-12-01T00:00:00.000Z',
            },
          }),
        ]
      );
    });
    dio.httpClientAdapter = adapter;

    await tester.pumpWidget(
      const MaterialApp(home: ListingApplicationsPage(accommodationId: 7)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thandi Mokoena'), findsOneWidget);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();

    final patch = adapter.requests.firstWhere((r) => r.method == 'PATCH');
    expect(patch.path, '/applications/5/status');
    expect(patch.data, {'status': 'approved'});
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
  });

  testWidgets('a conflict from the server is shown to the user',
      (tester) async {
    final adapter = _Adapter((o) {
      if (o.method == 'PATCH') {
        return (409, {'message': 'This listing has no available rooms'});
      }
      return (200, [_application(5, 'pending')]);
    });
    dio.httpClientAdapter = adapter;

    await tester.pumpWidget(
      const MaterialApp(home: ListingApplicationsPage(accommodationId: 7)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();

    expect(find.text('This listing has no available rooms'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
  });
}
