import 'dart:io';

/// The file a running capture holds locked, so a second capture on the
/// same directory cannot finish the first one's open files under it.
const captureLockName = '.capture.lock';

/// Thrown by [withCaptureLock] when it cannot take [captureLockName] in the
/// output directory: another capture holds it, or the filesystem cannot
/// lock at all.
class CaptureLockException implements Exception {
  const CaptureLockException.held(this.directory) : reason = null;

  const CaptureLockException.failed(this.directory, String this.reason);

  final String directory;

  /// Why locking failed, or null when another capture holds the lock.
  final String? reason;

  @override
  String toString() => reason == null
      ? 'another capture is running on $directory (it holds '
            '$captureLockName); stop it first'
      : 'cannot lock $directory${Platform.pathSeparator}$captureLockName: '
            '$reason';
}

/// Whether [e] from a non-blocking lock means another process holds it:
/// EACCES or EAGAIN from `fcntl` (EAGAIN is 11 on Linux, 35 on macOS), or
/// ERROR_LOCK_VIOLATION on Windows. Anything else, such as ENOLCK on a
/// network share, means the lock cannot work there.
bool _heldElsewhere(FileSystemException e) {
  final code = e.osError?.errorCode;
  if (Platform.isWindows) return code == 33;
  return code == 13 || code == (Platform.isMacOS ? 35 : 11);
}

/// Runs [body] holding [captureLockName] in [directory], which must exist,
/// and releases it when [body] ends. Throws a [CaptureLockException],
/// without running [body], if it cannot take the lock.
Future<void> withCaptureLock(
  String directory,
  Future<void> Function() body,
) async {
  CaptureLockException failed(FileSystemException e) =>
      CaptureLockException.failed(directory, e.osError?.message ?? e.message);

  final RandomAccessFile lock;
  try {
    lock = await File(
      '$directory${Platform.pathSeparator}$captureLockName',
    ).open(mode: FileMode.append);
  } on FileSystemException catch (e) {
    throw failed(e);
  }
  try {
    try {
      await lock.lock(FileLock.exclusive);
    } on FileSystemException catch (e) {
      throw _heldElsewhere(e)
          ? CaptureLockException.held(directory)
          : failed(e);
    }
    await body();
  } finally {
    // Closing the file releases the lock. The file stays: deleting it would
    // let a capture waiting on the old file and one creating a new one both
    // hold a lock.
    await lock.close();
  }
}
