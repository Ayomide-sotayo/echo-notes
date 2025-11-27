// ignore_for_file: avoid_print, unnecessary_brace_in_string_interps, unused_field
import 'package:echonotes/services/pdf_convert.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:audioplayers/audioplayers.dart'; // Changed from just_audio
import 'package:echonotes/features/notes/data/notes_model.dart';
import 'package:http/http.dart' as http;
import 'package:echonotes/services/hugging_face_service.dart';
import 'dart:async'; // Added for Timer

class NoteDetailScreen extends StatefulWidget {
  final Note note;
  const NoteDetailScreen({super.key, required this.note});
  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen>
    with TickerProviderStateMixin {
  final AudioPlayer _audioPlayer = AudioPlayer(); // Updated to use audioplayers
  final HuggingFaceService huggingFaceService = HuggingFaceService();
  final TextEditingController _questionController = TextEditingController();

  bool isPlaying = false;
  bool isSummarizing = false;
  bool isExtracting = false;
  bool isAnalyzing = false;
  bool isTranslating = false;
  bool isAnswering = false;

  // Audio progress tracking variables
  Duration _currentPosition = Duration.zero;
  Duration _totalDuration = Duration.zero;
  Timer? _positionTimer;

  late Note _updatedNote;

  late AnimationController _fadeController;
  late AnimationController _slideController;
  late AnimationController _pulseController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _pulseAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _updatedNote = widget.note;
    _initAnimations();
    _initAudioPlayer();
  }

  void _initAnimations() {
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.elasticOut),
    );

    _fadeController.forward();
    Future.delayed(const Duration(milliseconds: 200), () {
      _slideController.forward();
    });
  }

  void _showEditTranscriptionDialog() {
    final TextEditingController editController = TextEditingController(
      text: _updatedNote.transcription ?? '',
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (context) => Dialog(
            backgroundColor: Colors.transparent,
            child: Container(
              margin: const EdgeInsets.all(10),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6C63FF).withOpacity(0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4ECDC4).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.edit,
                            color: Color(0xFF4ECDC4),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Edit Transcription',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2D3436),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Text field
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F6FA),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFF4ECDC4).withOpacity(0.2),
                          width: 1,
                        ),
                      ),
                      child: TextField(
                        controller: editController,
                        maxLines: 8,
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.5,
                          color: Color(0xFF2D3436),
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Edit the transcription...',
                          hintStyle: TextStyle(color: Colors.grey),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.all(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Action buttons
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => Navigator.pop(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              decoration: BoxDecoration(
                                color: Colors.grey.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.grey.withOpacity(0.3),
                                  width: 1,
                                ),
                              ),
                              child: const Text(
                                'Cancel',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final newText = editController.text.trim();
                              if (newText.isNotEmpty) {
                                await _updateNoteInFirestore({
                                  'transcription': newText,
                                });
                                Navigator.pop(context);
                                _showSnackBar('Transcription updated!');
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF4ECDC4),
                                    Color(0xFF44A08D),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(
                                      0xFF4ECDC4,
                                    ).withOpacity(0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Text(
                                'Save',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  // Initialize audio player with listeners
  void _initAudioPlayer() {
    _audioPlayer.onDurationChanged.listen((duration) {
      setState(() {
        _totalDuration = duration;
      });
    });

    _audioPlayer.onPositionChanged.listen((position) {
      setState(() {
        _currentPosition = position;
      });
    });

    _audioPlayer.onPlayerComplete.listen((event) {
      setState(() {
        isPlaying = false;
        _currentPosition = Duration.zero;
      });
      _pulseController.stop();
      _pulseController.reset();
      _positionTimer?.cancel();
    });
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    _positionTimer?.cancel();
    _fadeController.dispose();
    _slideController.dispose();
    _pulseController.dispose();
    _questionController.dispose();
    super.dispose();
  }

  bool isGeneratingPDF = false;
  // Single method for PDF export via sharing
  Future<void> _exportPDF() async {
    setState(() => isGeneratingPDF = true);

    try {
      await PDFService.generateAndSharePDF(_updatedNote);
      _showSnackBar('PDF exported successfully!');
    } catch (e) {
      print('Error exporting PDF: $e');
      _showSnackBar('Error exporting PDF: $e', isError: true);
    } finally {
      setState(() => isGeneratingPDF = false);
    }
  }

  Future<bool> _isValidAudioUrl(String url) async {
    try {
      final response = await http.head(Uri.parse(url));
      return response.statusCode == 200;
    } catch (e) {
      print('Error checking audio URL: $e');
      return false;
    }
  }

  Future<void> _playAudio() async {
    if (_updatedNote.audioUrl == null) {
      _showSnackBar('No audio URL available', isError: true);
      return;
    }
    try {
      print('Checking audio URL: ${_updatedNote.audioUrl}');
      final isValid = await _isValidAudioUrl(_updatedNote.audioUrl!);
      if (!isValid) {
        _showSnackBar('Invalid or inaccessible audio URL', isError: true);
        return;
      }
      print('Playing audio: ${_updatedNote.audioUrl}');

      // Updated to use audioplayers API
      await _audioPlayer.play(UrlSource(_updatedNote.audioUrl!));
      setState(() => isPlaying = true);
      _pulseController.repeat(reverse: true);
    } catch (e) {
      print('Error playing audio: $e');
      _showSnackBar('Error playing audio: $e', isError: true);
    }
  }

  Future<void> _stopAudio() async {
    try {
      await _audioPlayer.stop();
      setState(() {
        isPlaying = false;
        _currentPosition = Duration.zero;
      });
      _pulseController.stop();
      _pulseController.reset();
      _positionTimer?.cancel();
    } catch (e) {
      print('Error stopping audio: $e');
      _showSnackBar('Error stopping audio: $e', isError: true);
    }
  }

  // Format duration to MM:SS
  String _formatDuration(Duration duration) {
    String minutes = duration.inMinutes.toString().padLeft(2, '0');
    String seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  // 🆕 Generate AI Summary
  Future<void> _generateSummary() async {
    if (_updatedNote.mainContent == null) {
      _showSnackBar('No content available for summarization', isError: true);
      return;
    }

    setState(() => isSummarizing = true);
    try {
      final aiSummary = await huggingFaceService.summarizeText(
        _updatedNote.mainContent!,
      );
      await _updateNoteInFirestore({'aiSummary': aiSummary});
      _showSnackBar('Summary generated successfully!');
    } catch (e) {
      print('Error generating summary: $e');
      _showSnackBar('Error generating summary: $e', isError: true);
    } finally {
      setState(() => isSummarizing = false);
    }
  }

  // 🆕 Extract Keywords & Action Items
  Future<void> _extractKeywordsAndActions() async {
    if (_updatedNote.mainContent == null) {
      _showSnackBar('No content available for analysis', isError: true);
      return;
    }

    setState(() => isExtracting = true);
    try {
      final keywords = await huggingFaceService.extractKeywords(
        _updatedNote.mainContent!,
      );
      final actionItems = await huggingFaceService.extractActionItems(
        _updatedNote.mainContent!,
      );

      await _updateNoteInFirestore({
        'keywords': keywords,
        'actionItems': actionItems,
      });
      _showSnackBar('Keywords and action items extracted!');
    } catch (e) {
      print('Error extracting data: $e');
      _showSnackBar('Error extracting data: $e', isError: true);
    } finally {
      setState(() => isExtracting = false);
    }
  }

  // 🆕 Analyze Sentiment
  Future<void> _analyzeSentiment() async {
    if (_updatedNote.mainContent == null) {
      _showSnackBar(
        'No content available for sentiment analysis',
        isError: true,
      );
      return;
    }

    setState(() => isAnalyzing = true);
    try {
      final sentiment = await huggingFaceService.analyzeSentiment(
        _updatedNote.mainContent!,
      );
      await _updateNoteInFirestore({'sentiment': sentiment});
      _showSnackBar(
        'Sentiment analyzed: $sentiment ${_updatedNote.sentimentEmoji}',
      );
    } catch (e) {
      print('Error analyzing sentiment: $e');
      _showSnackBar('Error analyzing sentiment: $e', isError: true);
    } finally {
      setState(() => isAnalyzing = false);
    }
  }

  // 🆕 Translate Text
  Future<void> _translateText(String language, String model) async {
    if (_updatedNote.mainContent == null) {
      _showSnackBar('No content available for translation', isError: true);
      return;
    }

    setState(() => isTranslating = true);
    try {
      final translation = await huggingFaceService.translateText(
        _updatedNote.mainContent!,
        model: model,
      );
      final currentTranslations =
          _updatedNote.translations ?? <String, String>{};
      currentTranslations[language] = translation;

      await _updateNoteInFirestore({'translations': currentTranslations});
      _showSnackBar('Translated to $language successfully!');
    } catch (e) {
      print('Error translating: $e');
      _showSnackBar('Error translating: $e', isError: true);
    } finally {
      setState(() => isTranslating = false);
    }
  }

  // 🆕 Answer Question
  Future<void> _answerQuestion() async {
    if (_updatedNote.mainContent == null ||
        _questionController.text.trim().isEmpty) {
      _showSnackBar('Need content and a question', isError: true);
      return;
    }

    setState(() => isAnswering = true);
    try {
      final question = _questionController.text.trim();
      final answer = await huggingFaceService.answerQuestion(
        _updatedNote.mainContent!,
        question,
      );

      final currentQA = _updatedNote.qaResults ?? <String, String>{};
      currentQA[question] = answer;

      await _updateNoteInFirestore({'qaResults': currentQA});
      _questionController.clear();
      _showSnackBar('Question answered!');
    } catch (e) {
      print('Error answering question: $e');
      _showSnackBar('Error answering question: $e', isError: true);
    } finally {
      setState(() => isAnswering = false);
    }
  }

  // Helper to update note in Firestore and refresh UI
  Future<void> _updateNoteInFirestore(Map<String, dynamic> updates) async {
    await FirebaseFirestore.instance
        .collection('notes')
        .doc(_updatedNote.id)
        .update(updates);

    // Refresh the note data
    final doc =
        await FirebaseFirestore.instance
            .collection('notes')
            .doc(_updatedNote.id)
            .get();
    setState(() {
      _updatedNote = Note.fromFirestore(doc);
    });
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : const Color(0xFF6C63FF),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date).inDays;

    if (difference == 0) {
      return 'Today at ${_formatTime(date)}';
    } else if (difference == 1) {
      return 'Yesterday at ${_formatTime(date)}';
    } else if (difference < 7) {
      return '${difference} days ago at ${_formatTime(date)}';
    } else {
      return '${date.day}/${date.month}/${date.year} at ${_formatTime(date)}';
    }
  }

  String _formatTime(DateTime date) {
    final hour =
        date.hour == 0 ? 12 : (date.hour > 12 ? date.hour - 12 : date.hour);
    final minute = date.minute.toString().padLeft(2, '0');
    final amPm = date.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $amPm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    SlideTransition(
                      position: _slideAnimation,
                      child: _buildNoteInfo(),
                    ),
                    const SizedBox(height: 24),
                    if (_updatedNote.type == 'text')
                      SlideTransition(
                        position: _slideAnimation,
                        child: _buildTextContent(),
                      )
                    else
                      SlideTransition(
                        position: _slideAnimation,
                        child: _buildAudioContent(),
                      ),

                    // 🆕 AI Features Section
                    const SizedBox(height: 24),
                    _buildAIFeaturesSection(),

                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        24,
        MediaQuery.of(context).padding.top + 20,
        24,
        30,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6C63FF), Color(0xFF8B7EFF)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.arrow_back,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _updatedNote.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        // 🆕 Sentiment indicator
                        if (_updatedNote.hasSentiment)
                          Text(
                            _updatedNote.sentimentEmoji,
                            style: const TextStyle(fontSize: 24),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatDate(_updatedNote.createdAt),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  _updatedNote.type == 'audio' ? Icons.mic : Icons.text_fields,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNoteInfo() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C63FF).withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors:
                        _updatedNote.type == 'audio'
                            ? [const Color(0xFF6C63FF), const Color(0xFF8B7EFF)]
                            : [
                              const Color(0xFFFFB74D),
                              const Color(0xFFFF9800),
                            ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  _updatedNote.type == 'audio' ? Icons.mic : Icons.edit_note,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_updatedNote.type.toUpperCase()} Note',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2D3436),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _updatedNote.type == 'audio'
                          ? 'Voice recording with AI analysis'
                          : 'Written text with AI insights',
                      style: const TextStyle(fontSize: 14, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // 🆕 Keywords display
          if (_updatedNote.hasKeywords) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Keywords',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[600],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  _updatedNote.keywords!
                      .map(
                        (keyword) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6C63FF).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            keyword,
                            style: const TextStyle(
                              color: Color(0xFF6C63FF),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      )
                      .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTextContent() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFB74D).withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFB74D).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.article,
                  color: Color(0xFFFFB74D),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Content',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FA),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              _updatedNote.summary ?? 'No content available',
              style: const TextStyle(
                fontSize: 16,
                height: 1.6,
                color: Color(0xFF2D3436),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioContent() {
    return Column(
      children: [
        if (_updatedNote.audioUrl != null) _buildAudioPlayer(),
        if (_updatedNote.transcription != null) ...[
          const SizedBox(height: 24),
          _buildTranscription(),
        ],
        if (_updatedNote.aiSummary != null) ...[
          const SizedBox(height: 24),
          _buildAIConversation(),
        ],
      ],
    );
  }

  Widget _buildAudioPlayer() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C63FF).withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.headphones,
                  color: Color(0xFF6C63FF),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Audio Player',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Progress Bar and Time
          if (_totalDuration.inSeconds > 0) ...[
            Column(
              children: [
                // Progress bar
                Container(
                  width: double.infinity,
                  height: 6,
                  decoration: BoxDecoration(
                    color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Stack(
                    children: [
                      Container(
                        width: double.infinity,
                        height: 6,
                        decoration: BoxDecoration(
                          color: Colors.grey[200],
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor:
                            _totalDuration.inSeconds > 0
                                ? _currentPosition.inSeconds /
                                    _totalDuration.inSeconds
                                : 0,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF6C63FF), Color(0xFF8B7EFF)],
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Time display
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatDuration(_currentPosition),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6C63FF),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      _formatDuration(_totalDuration),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],

          GestureDetector(
            onTap: isPlaying ? _stopAudio : _playAudio,
            child: AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: isPlaying ? _pulseAnimation.value : 1.0,
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors:
                            isPlaying
                                ? [Colors.red, const Color(0xFFFF4757)]
                                : [
                                  const Color(0xFF6C63FF),
                                  const Color(0xFF8B7EFF),
                                ],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (isPlaying
                                  ? Colors.red
                                  : const Color(0xFF6C63FF))
                              .withOpacity(0.3),
                          blurRadius: 15,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Icon(
                      isPlaying ? Icons.stop : Icons.play_arrow,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isPlaying ? 'Playing...' : 'Tap to play',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isPlaying ? Colors.red : const Color(0xFF6C63FF),
            ),
          ),
        ],
      ),
    );
  }

  // Rest of the build methods remain the same...
  // (I'll truncate here to stay within response limits, but all other methods remain unchanged)

  Widget _buildTranscription() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4ECDC4).withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4ECDC4).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.transcribe,
                      color: Color(0xFF4ECDC4),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Transcription',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2D3436),
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () => _showEditTranscriptionDialog(),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF4ECDC4).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.edit,
                    color: Color(0xFF4ECDC4),
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FA),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              _updatedNote.transcription ?? 'Processing...',
              style: const TextStyle(
                fontSize: 16,
                height: 1.6,
                color: Color(0xFF2D3436),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAIConversation() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C63FF).withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.psychology,
                  color: Color(0xFF6C63FF),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'AI Conversation',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // User message
          if (_updatedNote.transcription != null)
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF6C63FF), Color(0xFF8B7EFF)],
                  ),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'You',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _updatedNote.transcription!,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Colors.white,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          // AI response
          if (_updatedNote.aiSummary != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 280),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F6FA),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(4),
                    bottomRight: Radius.circular(20),
                  ),
                  border: Border.all(
                    color: const Color(0xFF6C63FF).withOpacity(0.1),
                    width: 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF4ECDC4), Color(0xFF44A08D)],
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.smart_toy,
                            color: Colors.white,
                            size: 12,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'AI Summary',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF4ECDC4),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _updatedNote.aiSummary!,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Color(0xFF2D3436),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // AI Features Section
  Widget _buildAIFeaturesSection() {
    if (_updatedNote.mainContent == null) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'AI Features',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Color(0xFF2D3436),
          ),
        ),
        const SizedBox(height: 16),

        // AI Action Buttons Row 1
        Row(
          children: [
            Expanded(
              child: _buildAIActionButton(
                icon: Icons.auto_awesome,
                label: 'Summary',
                color: const Color(0xFF4ECDC4),
                isLoading: isSummarizing,
                hasResult: _updatedNote.aiSummary != null,
                onTap: _generateSummary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildAIActionButton(
                icon: Icons.label,
                label: 'Keywords',
                color: const Color(0xFFFFB74D),
                isLoading: isExtracting,
                hasResult: _updatedNote.hasKeywords,
                onTap: _extractKeywordsAndActions,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // AI Action Buttons Row 2
        Row(
          children: [
            Expanded(
              child: _buildAIActionButton(
                icon: Icons.mood,
                label: 'Sentiment',
                color: const Color(0xFFE91E63),
                isLoading: isAnalyzing,
                hasResult: _updatedNote.hasSentiment,
                onTap: _analyzeSentiment,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: _buildTranslateButton()),
          ],
        ),
        const SizedBox(height: 12),
        // Replace the PDF button row in your _buildAIFeaturesSection() method
        Row(
          children: [
            Expanded(
              child: _buildAIActionButton(
                icon: Icons.picture_as_pdf,
                label: 'Export PDF',
                color: const Color(0xFF795548), // Brown color for PDF
                isLoading: isGeneratingPDF,
                hasResult:
                    false, // PDF generation doesn't have a persistent "result"
                onTap: _exportPDF,
              ),
            ),
            const SizedBox(width: 12),
            // You can add another feature here later, or leave it empty with a spacer
            Expanded(child: Container()), // Empty space for now
          ],
        ),
        // Action Items Section
        if (_updatedNote.hasActionItems) ...[
          const SizedBox(height: 24),
          _buildActionItemsCard(),
        ],

        // Sentiment Result
        if (_updatedNote.hasSentiment) ...[
          const SizedBox(height: 24),
          _buildSentimentCard(),
        ],

        // Translations Section
        if (_updatedNote.hasTranslations) ...[
          const SizedBox(height: 24),
          _buildTranslationsCard(),
        ],
        const SizedBox(height: 12),
        // Q&A Section
        const SizedBox(height: 24),
        _buildQASection(),
      ],
    );
  }

  Widget _buildAIActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required bool isLoading,
    required bool hasResult,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: hasResult ? color.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hasResult ? color : Colors.grey.withOpacity(0.3),
            width: hasResult ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            if (isLoading)
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              )
            else
              Icon(
                hasResult ? Icons.check_circle : icon,
                color: hasResult ? color : Colors.grey[600],
                size: 24,
              ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: hasResult ? color : Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTranslateButton() {
    return PopupMenuButton<String>(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color:
              _updatedNote.hasTranslations
                  ? const Color(0xFF9C27B0).withOpacity(0.1)
                  : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color:
                _updatedNote.hasTranslations
                    ? const Color(0xFF9C27B0)
                    : Colors.grey.withOpacity(0.3),
            width: _updatedNote.hasTranslations ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF9C27B0).withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            if (isTranslating)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF9C27B0)),
                ),
              )
            else
              Icon(
                _updatedNote.hasTranslations
                    ? Icons.check_circle
                    : Icons.translate,
                color:
                    _updatedNote.hasTranslations
                        ? const Color(0xFF9C27B0)
                        : Colors.grey[600],
                size: 24,
              ),
            const SizedBox(height: 8),
            Text(
              'Translate',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color:
                    _updatedNote.hasTranslations
                        ? const Color(0xFF9C27B0)
                        : Colors.grey[600],
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      itemBuilder:
          (context) => [
            // European Languages
            const PopupMenuItem(
              value: 'french',
              child: Row(
                children: [Text('🇫🇷'), SizedBox(width: 8), Text('French')],
              ),
            ),
            const PopupMenuItem(
              value: 'spanish',
              child: Row(
                children: [Text('🇪🇸'), SizedBox(width: 8), Text('Spanish')],
              ),
            ),
            const PopupMenuItem(
              value: 'german',
              child: Row(
                children: [Text('🇩🇪'), SizedBox(width: 8), Text('German')],
              ),
            ),
          ],
      onSelected: (language) async {
        // Handle only European languages
        String model;
        switch (language) {
          case 'french':
            model = 'Helsinki-NLP/opus-mt-en-fr';
            break;
          case 'spanish':
            model = 'Helsinki-NLP/opus-mt-en-es';
            break;
          case 'german':
            model = 'facebook/mbart-large-50-many-to-many-mmt';
            break;
          default:
            model = 'Helsinki-NLP/opus-mt-en-fr';
        }
        _translateText(language, model);
      },
    );
  }

  Widget _buildActionItemsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFB74D), width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFB74D).withOpacity(0.1),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.task_alt, color: const Color(0xFFFFB74D), size: 20),
              const SizedBox(width: 8),
              const Text(
                'Action Items',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...(_updatedNote.actionItems ?? [])
              .map(
                (item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFB74D),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF2D3436),
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ],
      ),
    );
  }

  Widget _buildSentimentCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE91E63), width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE91E63).withOpacity(0.1),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Text(
            _updatedNote.sentimentEmoji,
            style: const TextStyle(fontSize: 32),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sentiment Analysis',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2D3436),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Overall tone: ${_updatedNote.sentiment!.toUpperCase()}',
                  style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTranslationsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF9C27B0), width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF9C27B0).withOpacity(0.1),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.translate, color: const Color(0xFF9C27B0), size: 20),
              const SizedBox(width: 8),
              const Text(
                'Translations',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...(_updatedNote.translations?.entries ?? [])
              .map(
                (entry) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF9C27B0).withOpacity(0.05),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.key.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF9C27B0),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entry.value,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF2D3436),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ],
      ),
    );
  }

  Widget _buildQASection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C63FF).withOpacity(0.1),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.quiz, color: const Color(0xFF6C63FF), size: 20),
              const SizedBox(width: 8),
              const Text(
                'Ask Questions',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Question input
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F6FA),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TextField(
                    controller: _questionController,
                    decoration: const InputDecoration(
                      hintText: 'Ask a question about this note...',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(16),
                      hintStyle: TextStyle(color: Colors.grey),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: isAnswering ? null : _answerQuestion,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6C63FF), Color(0xFF8B7EFF)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child:
                      isAnswering
                          ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                          : const Icon(
                            Icons.send,
                            color: Colors.white,
                            size: 20,
                          ),
                ),
              ),
            ],
          ),

          // Previous Q&A results
          if (_updatedNote.hasQAResults) ...[
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 12),
            ...(_updatedNote.qaResults?.entries ?? [])
                .map(
                  (entry) => Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF6C63FF).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.help,
                                color: Color(0xFF6C63FF),
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.key,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF6C63FF),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F6FA),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.smart_toy,
                                color: Color(0xFF4ECDC4),
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.value,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF2D3436),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ],
        ],
      ),
    );
  }
}
