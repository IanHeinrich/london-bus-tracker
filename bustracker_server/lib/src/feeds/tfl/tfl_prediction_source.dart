import 'prediction_source.dart';
import 'tfl_client.dart';
import 'tfl_prediction_parsing.dart';

/// [PredictionSource] over the TfL Unified API.
///
/// TfL refreshes a prediction about once a minute and edge-caches answers
/// for 60 s, so callers gain nothing by asking more than every 30 s or so.
class TflPredictionSource implements PredictionSource {
  const TflPredictionSource(this._client);

  final TflClient _client;

  @override
  Future<List<Prediction>> atStop(String naptanId) async => parsePredictions(
    await _client.getJson(['StopPoint', naptanId, 'Arrivals']),
  );

  @override
  Future<List<Prediction>> forVehicle(String vehicleId) async =>
      parsePredictions(
        await _client.getJson(['Vehicle', vehicleId, 'Arrivals']),
      );
}
