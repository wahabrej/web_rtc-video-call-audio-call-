import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:fluttertoast/fluttertoast.dart';
import '../../core/utils/utils.dart';

class CallState {
  final String myUserName;
  final String callerUserName;
  final MediaStream? localStream;
  final MediaStream? remoteStream;
  final bool callStarted;
  final Map<String, dynamic>? incomingOffer;
  final String? incomingCallerSocketId;

  CallState({
    this.myUserName = '',
    this.callerUserName = '',
    this.localStream,
    this.remoteStream,
    this.callStarted = false,
    this.incomingOffer,
    this.incomingCallerSocketId,
  });

  CallState copyWith({
    String? myUserName,
    String? callerUserName,
    MediaStream? localStream,
    MediaStream? remoteStream,
    bool? callStarted,
    Map<String, dynamic>? incomingOffer,
    String? incomingCallerSocketId,
  }) {
    return CallState(
      myUserName: myUserName ?? this.myUserName,
      callerUserName: callerUserName ?? this.callerUserName,
      localStream: localStream ?? this.localStream,
      remoteStream: remoteStream ?? this.remoteStream,
      callStarted: callStarted ?? this.callStarted,
      incomingOffer: incomingOffer,
      incomingCallerSocketId: incomingCallerSocketId,
    );
  }

  CallState clearStream() {
    return CallState(
      myUserName: this.myUserName,
      callerUserName: '',
      callStarted: false,
      incomingOffer: null,
      incomingCallerSocketId: null,
    );
  }
}

class CallProvider with ChangeNotifier {
  // ====================================================================
  // === IMPORTANT: CONFIGURE YOUR BACKEND URL HERE ===
  // Use the correct URL based on your development environment.
  // ====================================================================
  String socketUrl = 'https://announced-coming-jeffrey-hr.trycloudflare.com'; // For Android emulator. Change as needed.

  IO.Socket? _socket;
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  bool _isAudioEnabled = true;
  bool _isVideoEnabled = true;

  bool get isAudioEnabled => _isAudioEnabled;
  bool get isVideoEnabled => _isVideoEnabled;
  IO.Socket? get socket => _socket;

  CallState _state = CallState();
  CallState get state => _state;

  Future<void> initSocket(String userToken) async {
    try {
      final bool isOnline = await Utils.isOnline();
      if (!isOnline) {
        Utils.showErrorToast(message: 'No internet connection');
        return;
      }

      _socket = IO.io(socketUrl, <String, dynamic>{
        'transports': ['websocket'],
        'autoConnect': true,
      });

      _socket?.onConnect((_) {
        print('Socket connected: ${_socket?.id}');
        _state = _state.copyWith(myUserName: userToken);
        _socket?.emit('set-user-id', userToken);
        notifyListeners();
      });

      _socket?.on('incoming-call', (data) {
        print('Incoming call from: ${data['from']}');
        _state = _state.copyWith(
          incomingOffer: data['offer'],
          incomingCallerSocketId: data['from'],
        );
        notifyListeners();
      });

      _socket?.on('answer', (data) {
        print('Received answer from: ${data['from']}');
        onReceiveAnswer(data);
      });

      _socket?.on('ice-candidate', (data) {
        handleIceCandidate(data);
      });

      _socket?.on('callEnded', (_) {
        print('Call ended by remote peer');
        endCall();
      });

      _socket?.onConnectError((error) {
        Utils.showErrorToast(message: 'Socket connection error: $error');
        print('Socket connection error: $error');
      });

      _socket?.on('connect_error', (error) {
        print('Connect error: $error');
      });

    } catch (error) {
      Utils.showErrorToast(message: 'Failed to initialize socket: $error');
      print('Failed to initialize socket: $error');
    }
  }

  @override
  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _localStream?.dispose();
    _remoteStream?.dispose();
    _peerConnection?.close();
    super.dispose();
  }

  Future<void> onCall({required String receiverUserId}) async {
    _state = _state.copyWith(callerUserName: receiverUserId);
    await _setupPeerConnection();
    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    print('Emitting offer to $receiverUserId');
    _socket?.emit('offer', {
      'targetId': receiverUserId,
      'offer': offer.toMap(),
      'from': _state.myUserName,
    });
  }

  Future<void> acceptCall() async {
    final offer = _state.incomingOffer;
    final callerId = _state.incomingCallerSocketId;

    if (offer == null || callerId == null) {
      Utils.showErrorToast(message: 'No pending call to accept.');
      return;
    }

    _state = _state.copyWith(callerUserName: callerId);
    await _setupPeerConnection();
    await _peerConnection?.setRemoteDescription(RTCSessionDescription(offer['sdp'], offer['type']));
    final answer = await _peerConnection?.createAnswer();
    await _peerConnection?.setLocalDescription(answer!);

    print('Emitting answer to $callerId');
    _socket?.emit('answer', {
      'targetId': callerId,
      'answer': answer?.toMap(),
      'from': _state.myUserName,
    });

    _state = _state.copyWith(incomingOffer: null, incomingCallerSocketId: null);
    notifyListeners();
  }

  void rejectCall() {
    final callerId = _state.incomingCallerSocketId;
    if (callerId != null) {
      _socket?.emit('callEnded', {'targetId': callerId});
    }
    _state = _state.copyWith(incomingOffer: null, incomingCallerSocketId: null);
    notifyListeners();
    Fluttertoast.showToast(msg: 'Call Rejected');
  }

  Future<void> onReceiveAnswer(Map<String, dynamic> data) async {
    try {
      final answer = RTCSessionDescription(data['answer']['sdp'], data['answer']['type']);
      await _peerConnection?.setRemoteDescription(answer);
    } catch (error) {
      Utils.showErrorToast(message: 'Error receiving answer: $error');
      print('Error receiving answer: $error');
    }
  }

  Future<void> _setupPeerConnection() async {
    final configuration = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ],
    };

    _peerConnection = await createPeerConnection(configuration);

    _peerConnection?.onIceCandidate = (candidate) {
      if (candidate.candidate != null) {
        print('Emitting ICE candidate to ${_state.callerUserName}');
        _socket?.emit('ice-candidate', {
          'targetId': _state.callerUserName,
          'candidate': candidate.toMap(),
        });
      }
    };

    _peerConnection?.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty && event.track.kind == 'video') {
        _remoteStream = event.streams[0];
        _state = _state.copyWith(remoteStream: _remoteStream);
        notifyListeners();
      }
    };

    _peerConnection?.onConnectionState = (state) {
      print('PeerConnection state: $state');
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _state = _state.copyWith(callStarted: true);
        notifyListeners();
        Fluttertoast.showToast(msg: 'Call Started', backgroundColor: Colors.green);
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        if (_state.callStarted) {
          endCall();
        }
      }
    };

    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'video': true,
        'audio': true,
      });
      _localStream?.getTracks().forEach((track) {
        _peerConnection?.addTrack(track, _localStream!);
      });
      _state = _state.copyWith(localStream: _localStream);
      notifyListeners();
    } catch (e) {
      Utils.showErrorToast(message: 'Failed to get media stream: $e');
      print('Failed to get media stream: $e');
    }
  }

  void handleIceCandidate(Map<String, dynamic> data) {
    if (data['candidate'] != null) {
      final candidateData = data['candidate'];
      final candidate = RTCIceCandidate(
        candidateData['candidate'],
        candidateData['sdpMid'],
        candidateData['sdpMLineIndex'],
      );
      print('Adding ICE candidate: ${candidate.candidate}');
      _peerConnection?.addCandidate(candidate);
    }
  }

  Future<void> toggleAudio() async {
    if (_localStream != null) {
      _isAudioEnabled = !_isAudioEnabled;
      _localStream!.getAudioTracks().forEach((track) {
        track.enabled = _isAudioEnabled;
      });
      notifyListeners();
      Fluttertoast.showToast(msg: 'Audio ${_isAudioEnabled ? "On" : "Off"}');
    }
  }

  Future<void> toggleVideo() async {
    if (_localStream != null) {
      _isVideoEnabled = !_isVideoEnabled;
      _localStream!.getVideoTracks().forEach((track) {
        track.enabled = _isVideoEnabled;
      });
      notifyListeners();
      Fluttertoast.showToast(msg: 'Video ${_isVideoEnabled ? "On" : "Off"}');
    }
  }

  Future<void> endCall() async {
    try {
      if (_socket?.connected ?? false) {
        _socket?.emit('callEnded', {'targetId': _state.callerUserName});
      }

      if (_localStream != null) {
        for (var track in _localStream!.getTracks()) {
          await track.stop();
        }
        await _localStream!.dispose();
      }
      if (_remoteStream != null) {
        await _remoteStream!.dispose();
      }
      await _peerConnection?.close();
      _peerConnection = null;
      _localStream = null;
      _remoteStream = null;
      _state = _state.clearStream();
      notifyListeners();
      Fluttertoast.showToast(
        msg: 'Call Ended',
        backgroundColor: Colors.red,
        textColor: Colors.white,
      );
    } catch (e) {
      Utils.showErrorToast(message: 'Error ending call: $e');
      print('Error ending call: $e');
    }
  }
}