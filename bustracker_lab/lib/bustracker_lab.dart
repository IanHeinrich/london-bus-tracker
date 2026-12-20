/// Capture, load and backtest tools for bustracker. Never shipped.
///
/// Exports what the command line and the tests use.
library;

export 'src/backtest/along_line.dart'
    show alongLineModels, kalmanModel, placeOnLine, scoreAlongLine;
export 'src/backtest/error_summary.dart' show ErrorSummary;
export 'src/backtest/fixes_reader.dart' show readCaptureTracks;
export 'src/backtest/report.dart'
    show BacktestInputs, BacktestOptions, backtestReport;
export 'src/backtest/straight_line_models.dart' show constantVelocityModel;
export 'src/backtest/tracks.dart'
    show CapturedFix, readRouteLine, readVehicleTracks;
export 'src/capture/capture_http.dart' show CaptureHttp, CaptureResponse;
export 'src/capture/capture_lock.dart' show captureLockName;
export 'src/capture/capture_options.dart'
    show
        CaptureEnvironment,
        gigabyte,
        londonBoundingBox,
        routeSnapshotStateName;
export 'src/capture/traffic_records.dart'
    show maxCommentChars, tomTomIncidentFields, trafficSamplePoints;
export 'src/cli/backtest_command.dart' show backtestCommand;
export 'src/cli/capture_command.dart' show captureCommand;
export 'src/cli/load_command.dart' show loadCommand;
export 'src/cli/stream_smoke_command.dart' show streamSmokeCommand;
export 'src/cli/usage.dart' show exitUsage;
export 'src/load/load_plan.dart' show LoadPlan;
export 'src/load/load_report.dart' show loadReport;
export 'src/load/load_runner.dart' show runLoad;
export 'src/load/load_transport.dart' show LoadTransport;
export 'src/smoke/stream_smoke.dart'
    show LiveStreamOpener, StreamSmokeResult, runStreamSmoke, smokeBox;
