import 'dart:io';
import 'package:echonotes/services/assembly_ai_services.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:echonotes/features/auth/logic/auth_services.dart';
import 'package:echonotes/features/notes/data/notes_model.dart';
import 'package:echonotes/services/permission_services.dart';

class NewNoteScreen extends StatefulWidget {
  const NewNoteScreen({super.key});

  @override
  State<NewNoteScreen> createState() => _NewNoteScreenState();
}

class _NewNoteScreenState extends State<NewNoteScreen> with TickerProviderStateMixin {
  final AuthService authService = AuthService();
  final PermissionService permissionService = PermissionService();
  final AssemblyAIService assemblyAIService = AssemblyAIService();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();
  
  bool isLoading = false;
  bool isRecording = false;
  bool showTextFields = false;
  bool isProcessing = false; // New state for processing
  String? _audioPath;
  String _currentProcessingStep = ''; // Track current step
  
  late AnimationController _pulseController;
  late AnimationController _slideController;
  late AnimationController _processingController; // New animation controller
  late Animation<double> _pulseAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<double> _processingAnimation; // New animation for processing

  @override
  void initState() {
    super.initState();
    _initRecorder();
    _initAnimations();
  }

  void _initAnimations() {
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _processingController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));
    
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _slideController, curve: Curves.easeInOut),
    );

    _processingAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _processingController, curve: Curves.easeInOut),
    );
  }

  Future<void> _initRecorder() async {
    await _recorder.openRecorder();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _recorder.closeRecorder();
    _pulseController.dispose();
    _slideController.dispose();
    _processingController.dispose();
    super.dispose();
  }

  Future<void> _saveTextNote() async {
    final user = authService.getCurrentUser();
    if (user == null) {
      _showSnackBar('No user logged in', isError: true);
      return;
    }

    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty || content.isEmpty) {
      _showSnackBar('Please fill in title and content', isError: true);
      return;
    }

    setState(() => isLoading = true);
    try {
      await FirebaseFirestore.instance.collection('notes').add(
        Note(
          id: '',
          userId: user.uid,
          title: title,
          createdAt: DateTime.now(),
          summary: content,
          type: 'text',
        ).toFirestore(),
      );
      Navigator.pop(context);
      _showSnackBar('Text note saved successfully!');
    } catch (e) {
      _showSnackBar('Error saving note: $e', isError: true);
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _startRecording() async {
    final hasPermission = await permissionService.requestMicrophonePermission();
    if (!hasPermission) {
      _showSnackBar('Microphone permission denied', isError: true);
      return;
    }

    final dir = await getTemporaryDirectory();
    _audioPath = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}.aac';
    print('Recording to: $_audioPath');
    await _recorder.startRecorder(toFile: _audioPath, codec: Codec.aacADTS);
    setState(() => isRecording = true);
    _pulseController.repeat(reverse: true);
  }

  Future<void> _stopRecording() async {
    await _recorder.stopRecorder();
    setState(() => isRecording = false);
    _pulseController.stop();

    final user = authService.getCurrentUser();
    if (user == null || _audioPath == null) {
      _showSnackBar('Error: No user or audio file', isError: true);
      return;
    }

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      _showSnackBar('Please enter a title', isError: true);
      return;
    }

    // Start processing animation and show processing steps
    setState(() {
      isProcessing = true;
      _currentProcessingStep = 'Preparing audio file...';
    });
    _processingController.repeat(reverse: true);

    try {
      // Step 1: Prepare file
      final file = File(_audioPath!);
      print('File size: ${await file.length()} bytes');
      
      await Future.delayed(const Duration(milliseconds: 500)); // Small delay for UX
      
      // Step 2: Upload to Supabase
      setState(() {
        _currentProcessingStep = 'Uploading audio to cloud...';
      });
      
      final fileName = '${user.uid}/${DateTime.now().millisecondsSinceEpoch}.aac';
      print('Uploading to Supabase: audio_bucket/$fileName');
      await Supabase.instance.client.storage
          .from('audio_bucket')
          .upload(fileName, file);
      final audioUrl = Supabase.instance.client.storage.from('audio_bucket').getPublicUrl(fileName);
      print('Audio URL: $audioUrl');

      // Step 3: Transcribe audio
      setState(() {
        _currentProcessingStep = 'Transcribing your audio...';
      });
      
      final transcription = await assemblyAIService.transcribeAudio(audioUrl);
      print('Transcription: $transcription');

      // Step 4: Save to database
      setState(() {
        _currentProcessingStep = 'Saving your note...';
      });

      await FirebaseFirestore.instance.collection('notes').add(
        Note(
          id: '',
          userId: user.uid,
          title: title,
          createdAt: DateTime.now(),
          audioUrl: audioUrl,
          transcription: transcription,
          type: 'audio',
        ).toFirestore(),
      );

      // Step 5: Complete
      setState(() {
        _currentProcessingStep = 'Complete! 🎉';
      });
      
      await Future.delayed(const Duration(milliseconds: 1000));
      
      Navigator.pop(context);
      _showSnackBar('Audio note saved! Use AI features in the details screen');
    } catch (e) {
      print('Error saving audio note: $e');
      _showSnackBar('Error saving audio note: $e', isError: true);
    } finally {
      setState(() {
        isProcessing = false;
        _currentProcessingStep = '';
      });
      _processingController.stop();
      _processingController.reset();
      
      if (_audioPath != null) {
        await File(_audioPath!).delete();
        print('Deleted temporary file: $_audioPath');
      }
    }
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

  void _toggleTextFields() {
    setState(() {
      showTextFields = !showTextFields;
    });
    if (showTextFields) {
      _slideController.forward();
    } else {
      _slideController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: Stack(
        children: [
          Column(
            children: [
              _buildHeader(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      _buildRecordingSection(),
                      const SizedBox(height: 24),
                      _buildOrDivider(),
                      const SizedBox(height: 24),
                      _buildTextNoteToggle(),
                      if (showTextFields) ...[
                        const SizedBox(height: 24),
                        _buildTextFields(),
                      ],
                      const SizedBox(height: 100),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // Processing overlay
          if (isProcessing) _buildProcessingOverlay(),
        ],
      ),
    );
  }

  Widget _buildProcessingOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.7),
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(40),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Animated processing indicator
              AnimatedBuilder(
                animation: _processingAnimation,
                builder: (context, child) {
                  return Transform.scale(
                    scale: 0.8 + (_processingAnimation.value * 0.2),
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6C63FF), Color(0xFF8B7EFF)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),
              Text(
                'Processing Your Note',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2D3436),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _currentProcessingStep,
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.grey,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              // Progress indicator
              Container(
                width: double.infinity,
                height: 6,
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: BorderRadius.circular(3),
                ),
                child: AnimatedBuilder(
                  animation: _processingAnimation,
                  builder: (context, child) {
                    return Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF6C63FF).withOpacity(0.3),
                            const Color(0xFF6C63FF),
                            const Color(0xFF8B7EFF),
                          ],
                          stops: [
                            0.0,
                            _processingAnimation.value,
                            _processingAnimation.value + 0.1,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 20, 24, 30),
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
                  child: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                ),
              ),
              const Expanded(
                child: Center(
                  child: Text(
                    'Create Note',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 36),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.tips_and_updates, color: Colors.white, size: 20),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Record your thoughts or type them out - your choice!',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordingSection() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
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
          const Icon(
            Icons.mic,
            size: 32,
            color: Color(0xFF6C63FF),
          ),
          const SizedBox(height: 16),
          const Text(
            'Voice Note',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2D3436),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isRecording 
                ? 'Recording your voice...' 
                : 'Tap to start recording your thoughts',
            style: const TextStyle(
              fontSize: 16,
              color: Colors.grey,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          if (!isRecording) ...[
            _buildTitleField(),
            const SizedBox(height: 24),
          ],
          GestureDetector(
            onTap: isRecording ? _stopRecording : _startRecording,
            child: AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: isRecording ? _pulseAnimation.value : 1.0,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isRecording 
                            ? [Colors.red, const Color(0xFFFF4757)]
                            : [const Color(0xFF6C63FF), const Color(0xFF8B7EFF)],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (isRecording ? Colors.red : const Color(0xFF6C63FF)).withOpacity(0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Icon(
                      isRecording ? Icons.stop : Icons.mic,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isRecording ? 'Tap to stop' : 'Hold to record',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isRecording ? Colors.red : const Color(0xFF6C63FF),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrDivider() {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.transparent, Colors.grey.withOpacity(0.5)],
              ),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.withOpacity(0.3)),
          ),
          child: const Text(
            'OR',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.grey.withOpacity(0.5), Colors.transparent],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTextNoteToggle() {
    return GestureDetector(
      onTap: _toggleTextFields,
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: showTextFields ? const Color(0xFF6C63FF) : Colors.grey.withOpacity(0.3),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: (showTextFields ? const Color(0xFF6C63FF) : Colors.grey).withOpacity(0.1),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(
              Icons.edit_note,
              size: 32,
              color: showTextFields ? const Color(0xFF6C63FF) : Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              'Text Note',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: showTextFields ? const Color(0xFF6C63FF) : const Color(0xFF2D3436),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              showTextFields 
                  ? 'Fill out the fields below' 
                  : 'Tap to write your thoughts',
              style: const TextStyle(
                fontSize: 16,
                color: Colors.grey,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: showTextFields 
                    ? const Color(0xFF6C63FF).withOpacity(0.1)
                    : Colors.grey.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                showTextFields ? 'Hide Fields' : 'Show Fields',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: showTextFields ? const Color(0xFF6C63FF) : Colors.grey,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleField() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FA),
        borderRadius: BorderRadius.circular(16),
      ),
      child: TextField(
        controller: _titleController,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        decoration: const InputDecoration(
          labelText: 'Note Title',
          hintText: 'Enter a title for your note',
          border: InputBorder.none,
          contentPadding: EdgeInsets.all(20),
          labelStyle: TextStyle(color: Color(0xFF6C63FF)),
        ),
      ),
    );
  }

  Widget _buildTextFields() {
    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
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
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F6FA),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  controller: _titleController,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                  decoration: const InputDecoration(
                    labelText: 'Note Title',
                    hintText: 'Enter a title for your note',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(20),
                    labelStyle: TextStyle(color: Color(0xFF6C63FF)),
                    prefixIcon: Icon(Icons.title, color: Color(0xFF6C63FF)),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F6FA),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TextField(
                  controller: _contentController,
                  maxLines: 8,
                  style: const TextStyle(fontSize: 16, height: 1.5),
                  decoration: const InputDecoration(
                    labelText: 'Content',
                    hintText: 'Write your thoughts here...',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(20),
                    labelStyle: TextStyle(color: Color(0xFF6C63FF)),
                    prefixIcon: Padding(
                      padding: EdgeInsets.only(bottom: 140),
                      child: Icon(Icons.edit, color: Color(0xFF6C63FF)),
                    ),
                    alignLabelWithHint: true,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: isLoading ? null : _saveTextNote,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6C63FF),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text(
                          'Save Text Note',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}