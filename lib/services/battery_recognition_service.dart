import '../models/task.dart';

abstract interface class BatteryCandidateRecognizer {
  Future<List<BatteryItem>> recognizeBatteryCandidates(String imagePath);
}
