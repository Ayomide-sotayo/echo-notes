import 'dart:convert';
import 'package:http/http.dart' as http;

class AssemblyAIService {
  final String apiKey = 'e0830442bbb84accaa9dfb76200e2d45';
  final String baseUrl = 'https://api.assemblyai.com/v2';

  Future<String?> transcribeAudio(String audioUrl) async {
    try {
      // Submit audio for transcription
      final response = await http.post(
        Uri.parse('$baseUrl/transcript'),
        headers: {
          'Authorization': apiKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'audio_url': audioUrl,
        }),
      );

      if (response.statusCode != 200) {
        print('Error submitting transcription: ${response.body}');
        return null;
      }

      final transcriptId = jsonDecode(response.body)['id'];

      // Poll for transcription result
      while (true) {
        final statusResponse = await http.get(
          Uri.parse('$baseUrl/transcript/$transcriptId'),
          headers: {'Authorization': apiKey},
        );

        final result = jsonDecode(statusResponse.body);
        final status = result['status'];

        if (status == 'completed') {
          return result['text'];
        } else if (status == 'failed' || status == 'error') {
          print('Transcription failed: ${result['error']}');
          return null;
        }

        await Future.delayed(const Duration(seconds: 2)); // Poll every 2 seconds
      }
    } catch (e) {
      print('Error transcribing audio: $e');
      return null;
    }
  }
}