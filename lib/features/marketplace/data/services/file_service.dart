import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:http_parser/http_parser.dart';
import 'package:rapid_app/core/services/api_service.dart';

import '../models/json.dart';

enum FilePurpose { identity, credential, providerPhoto, issue, chat, repair }

/// A file the backend would refuse. [message] is for the user.
class UnsupportedFile implements Exception {
  final String message;
  const UnsupportedFile(this.message);
}

class FileService {
  final ApiService _api;

  /// Recent photos, newest last. Memory only, so nothing private is left on the
  /// phone. Identity and credential files never go in.
  final Map<String, Uint8List> _photos = {};
  static const _maxPhotos = 40;

  FileService(this._api);

  /// Uploads a file and returns its ID.
  Future<String> upload(Uint8List bytes, FilePurpose purpose) async {
    final allowsPdf =
        purpose == FilePurpose.identity || purpose == FilePurpose.credential;
    final kind = sniffFileType(bytes);
    if (kind == null || (kind == 'pdf' && !allowsPdf)) {
      throw UnsupportedFile(
        allowsPdf
            ? 'Choose a JPEG, PNG or WebP photo, or a PDF.'
            : 'Choose a JPEG, PNG or WebP photo.',
      );
    }
    final maxMegabytes = kind == 'pdf' ? 10 : 5;
    if (bytes.length > maxMegabytes * 1024 * 1024) {
      throw UnsupportedFile('That file is larger than $maxMegabytes MB.');
    }

    final response = await _api.post(
      '/api/File/Upload',
      data: FormData.fromMap({
        'purpose': purpose.index,
        'file': MultipartFile.fromBytes(
          bytes,
          filename: 'upload.${kind == 'jpeg' ? 'jpg' : kind}',
          contentType: kind == 'pdf'
              ? MediaType('application', 'pdf')
              : MediaType('image', kind),
        ),
      }),
      options: Options(
        sendTimeout: const Duration(minutes: 2),
        receiveTimeout: const Duration(minutes: 1),
        extra: {ApiService.noLogKey: true},
      ),
    );
    final body = response.data;
    final data = body is Json ? body['data'] : null;
    final id = data is Json ? data.str('fileId') : null;
    if (id == null) throw const FormatException('Missing file ID');
    if (!allowsPdf) _remember(id, bytes);
    return id;
  }

  /// [sensitive] files are never kept, not even in memory.
  Future<Uint8List> load(String fileId, {bool sensitive = false}) async {
    final known = _photos[fileId];
    if (known != null) return known;
    final response = await _api.get(
      '/api/File/GetFile/$fileId',
      options: Options(
        responseType: ResponseType.bytes,
        headers: {'Accept': '*/*'},
        extra: {ApiService.noLogKey: true},
      ),
    );
    final bytes = Uint8List.fromList((response.data as List).cast<int>());
    if (!sensitive) _remember(fileId, bytes);
    return bytes;
  }

  /// Removes a file that was not used yet. The backend deletes unused files
  /// after a day anyway, so a failure does not matter.
  Future<void> discard(String fileId) async {
    _photos.remove(fileId);
    try {
      await _api.delete('/api/File/DeleteFile/$fileId');
    } catch (_) {}
  }

  void clear() => _photos.clear();

  void _remember(String id, Uint8List bytes) {
    _photos.remove(id);
    _photos[id] = bytes;
    if (_photos.length > _maxPhotos) _photos.remove(_photos.keys.first);
  }
}

/// Reads the type from the first bytes, because the name of a converted photo
/// can still end in `.heic`. Null for anything the backend refuses.
String? sniffFileType(List<int> b) {
  bool at(int offset, List<int> expected) {
    if (b.length < offset + expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (b[offset + i] != expected[i]) return false;
    }
    return true;
  }

  if (at(0, [0xFF, 0xD8, 0xFF])) return 'jpeg';
  if (at(0, [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)) return 'webp';
  if (at(0, '%PDF'.codeUnits)) return 'pdf';
  return null;
}
