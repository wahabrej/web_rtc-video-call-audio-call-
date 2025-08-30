import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'video_call_provider.dart';

class CallScreen extends StatefulWidget {
  final String receiverUserId;

  const CallScreen({required this.receiverUserId, super.key});

  @override
  _CallScreenState createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  @override
  void initState() {
    super.initState();
    _initializeRenderers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<CallProvider>(context, listen: false).onCall(receiverUserId: widget.receiverUserId);
    });
  }

  Future<void> _initializeRenderers() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
  }

  @override
  void dispose() {
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CallProvider>(
      builder: (context, callProvider, child) {
        final state = callProvider.state;

        if (state.localStream != null && _localRenderer.srcObject != state.localStream) {
          _localRenderer.srcObject = state.localStream;
        }
        if (state.remoteStream != null && _remoteRenderer.srcObject != state.remoteStream) {
          _remoteRenderer.srcObject = state.remoteStream;
        }

        return WillPopScope(
          onWillPop: () async {
            callProvider.endCall();
            return true;
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(state.callStarted ? 'Calling ${state.callerUserName}' : 'Connecting...'),
            ),
            body: Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      _buildRemoteVideo(state),
                      _buildLocalVideo(state),
                    ],
                  ),
                ),
                _buildControls(context, callProvider),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRemoteVideo(CallState state) {
    if (state.remoteStream != null && state.callStarted) {
      return Container(
        color: Colors.black,
        child: RTCVideoView(
          _remoteRenderer,
          mirror: false,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        ),
      );
    }
    return Container(
      color: Colors.grey[800],
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              'Waiting for remote video...',
              style: TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocalVideo(CallState state) {
    if (state.localStream != null && state.callStarted) {
      return Positioned(
        bottom: 20,
        right: 20,
        width: 120,
        height: 160,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white, width: 2),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: RTCVideoView(
            _localRenderer,
            mirror: true,
            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
          ),
        ),
      );
    }
    return Container();
  }

  Widget _buildControls(BuildContext context, CallProvider callProvider) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          FloatingActionButton(
            heroTag: 'audio_toggle',
            onPressed: () {
              callProvider.toggleAudio();
            },
            backgroundColor: callProvider.isAudioEnabled ? Colors.blue : Colors.grey,
            child: Icon(callProvider.isAudioEnabled ? Icons.mic : Icons.mic_off),
          ),
          FloatingActionButton(
            heroTag: 'call_end',
            onPressed: () {
              callProvider.endCall();
              Navigator.pop(context);
            },
            backgroundColor: Colors.red,
            child: const Icon(Icons.call_end),
          ),
          FloatingActionButton(
            heroTag: 'video_toggle',
            onPressed: () {
              callProvider.toggleVideo();
            },
            backgroundColor: callProvider.isVideoEnabled ? Colors.blue : Colors.grey,
            child: Icon(callProvider.isVideoEnabled ? Icons.videocam : Icons.videocam_off),
          ),
        ],
      ),
    );
  }
}