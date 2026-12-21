import 'dart:io';
import 'dart:typed_data';

import 'package:airport_ledger/models/task.dart';
import 'package:airport_ledger/services/pdf_export_service.dart';
import 'package:airport_ledger/services/photo_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('photo compression uses category-specific longest-side profiles', () {
    final img.Image source = img.Image(width: 3000, height: 1500);
    img.fill(source, color: img.ColorRgb8(180, 200, 220));
    final Uint8List original = Uint8List.fromList(img.encodePng(source));

    final Uint8List sign = PhotoStorage.compressBytes(
      original,
      profile: PhotoCompressionProfile.sign,
    );
    final Uint8List luggage = PhotoStorage.compressBytes(
      original,
      profile: PhotoCompressionProfile.luggage,
    );
    final img.Image? signDecoded = img.decodeJpg(sign);
    final img.Image? luggageDecoded = img.decodeJpg(luggage);

    expect(signDecoded!.width, 2000);
    expect(luggageDecoded!.width, 1600);
    expect(PhotoCompressionProfile.sign.quality, 85);
    expect(PhotoCompressionProfile.luggage.quality, lessThanOrEqualTo(80));
  });

  test('PDF planner prefers the complete sign photo after withdrawal', () {
    final Task task = Task(
      id: 't1',
      notifyTime: 1,
      leaveTime: 900,
      checkCompleteTime: 800,
      fields: const TaskFields(gate: '562'),
    );
    final List<TaskPhoto> photos = <TaskPhoto>[
      TaskPhoto(
        id: 1,
        taskId: 't1',
        path: '/before.jpg',
        kind: PhotoKind.sign,
        createdAt: 100,
      ),
      TaskPhoto(
        id: 2,
        taskId: 't1',
        path: '/after.jpg',
        kind: PhotoKind.sign,
        createdAt: 1000,
      ),
      TaskPhoto(
        id: 3,
        taskId: 't1',
        path: '/luggage.jpg',
        kind: PhotoKind.luggage,
        createdAt: 1100,
      ),
    ];

    final List<TaskPhoto> chosen = PdfPagePlanner.selectSignPhotos(
      tasks: <Task>[task],
      photos: photos,
      selectedTaskIds: <String>{'t1'},
      excludedPhotoIds: const <int>{},
    );

    expect(chosen.single.path, '/after.jpg');
  });

  test('PDF uses one sign image per page and excludes other photo categories', () async {
    final Directory dir = await Directory.systemTemp.createTemp('pdf_test_');
    addTearDown(() => dir.delete(recursive: true));
    final List<String> paths = <String>[];
    for (int i = 0; i < 2; i += 1) {
      final img.Image image = img.Image(width: 120, height: 80);
      img.fill(image, color: img.ColorRgb8(200 + i, 220, 230));
      final File file = File('${dir.path}/sign$i.jpg');
      await file.writeAsBytes(img.encodeJpg(image));
      paths.add(file.path);
    }

    final Uint8List pdf = await const PdfExportService().buildPdfBytes(paths);
    final String signature = String.fromCharCodes(pdf.take(4));
    final String raw = String.fromCharCodes(pdf);
    final int pageObjects = RegExp(
      r'/Type\s*/Page(?!s)',
    ).allMatches(raw).length;

    expect(signature, '%PDF');
    expect(pageObjects, 2);
  });

  test('structured PDF uses task fields instead of embedded photos', () async {
    Task task(String id, String flightNo, int baggageCount) {
      return Task(
        id: id,
        notifyTime: DateTime(2026, 12, 19, 12, 13).millisecondsSinceEpoch,
        arriveTime: DateTime(2026, 12, 19, 12, 18).millisecondsSinceEpoch,
        startCheckTime: DateTime(2026, 12, 19, 12, 22).millisecondsSinceEpoch,
        checkCompleteTime: DateTime(
          2026,
          12,
          19,
          12,
          47,
        ).millisecondsSinceEpoch,
        leaveTime: DateTime(2026, 12, 19, 12, 48).millisecondsSinceEpoch,
        fields: TaskFields(
          airline: '中国南方航空',
          flightNo: flightNo,
          aircraftNo: 'B-32GE',
          gate: '568A',
          baggageCount: baggageCount,
          securityStaff: const <String>['黄冠智', '王旭'],
          carrierRep: '邱婷',
        ),
      );
    }

    final Uint8List pdf = await const PdfExportService().buildStructuredPdfBytes(<Task>[
      task('one', 'CZ3561', 7),
      task('zero', 'CZ3562', 0),
    ]);
    final String raw = String.fromCharCodes(pdf);
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    expect(
      RegExp(r'/Type\s*/Page(?!s)').allMatches(raw).length,
      2,
    );
    expect(raw, isNot(contains('/Subtype /Image')));
  });
}
