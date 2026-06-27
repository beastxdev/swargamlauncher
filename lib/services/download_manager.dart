import 'package:dio/dio.dart';

class DownloadManager {
  DownloadManager() : _dio = Dio();

  final Dio _dio;

  Future<void> downloadFile({
    required String url,
    required String savePath,
    required void Function(double progress) onProgress,
  }) {
    return _dio.download(
      url,
      savePath,
      onReceiveProgress: (received, total) {
        if (total <= 0) {
          onProgress(0);
          return;
        }
        onProgress(received / total);
      },
    );
  }
}
