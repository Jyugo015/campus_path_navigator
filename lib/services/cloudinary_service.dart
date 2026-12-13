import 'dart:convert';
import 'package:http/http.dart' as http;

// ─────────────────────────────────────────────────────────────────────────────
// CLOUDINARY CONFIG  ←  REPLACE THESE TWO VALUES
//
// 1. cloudName    — from your Cloudinary Dashboard (e.g. "dxxxxxx")
// 2. uploadPreset — Settings → Upload → Upload presets → an UNSIGNED preset
//
// Unsigned uploads need no secret key, so it's safe to ship in the app.
// ─────────────────────────────────────────────────────────────────────────────
const String _cloudName = 'daf1gogs3';
const String _uploadPreset = 'campus_nav';

class CloudinaryService {
  static bool get isConfigured =>
      _cloudName != 'YOUR_CLOUD_NAME' &&
      _uploadPreset != 'YOUR_UNSIGNED_PRESET';

  /// Uploads an image file to Cloudinary and returns its secure URL.
  /// Throws on failure so the caller can show an error.
  static Future<String> uploadImage(String filePath) async {
    if (!isConfigured) {
      throw Exception('Cloudinary not configured. Set cloudName & uploadPreset.');
    }

    final uri =
        Uri.parse('https://api.cloudinary.com/v1_1/$_cloudName/image/upload');

    final request = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = _uploadPreset
      ..fields['folder'] = 'campus_nav'
      ..files.add(await http.MultipartFile.fromPath('file', filePath));

    final streamed = await request.send().timeout(const Duration(seconds: 30));
    final response = await http.Response.fromStream(streamed);

    if (response.statusCode == 200) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      return data['secure_url'] as String;
    }
    throw Exception('Upload failed (${response.statusCode}).');
  }
}
