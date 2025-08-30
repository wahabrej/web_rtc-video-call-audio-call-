import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'feature/screens/call_screen.dart';
import 'feature/screens/video_call_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<Map<String, String>> _users = [
    {
      'id': 'obyHavI4lqqJmvEIAAAp',
      'name': 'Alice',
    },
    {
      'id': 'IxuFJzfrjiLHYeikAAAr',
      'name': 'Bob',
    },

  ];

  final String _myUserId = 'obyHavI4lqqJmvEIAAAp';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<CallProvider>(context, listen: false);
      provider.initSocket(_myUserId);
      provider.addListener(_handleIncomingCall);
    });
  }

  void _handleIncomingCall() {
    final provider = Provider.of<CallProvider>(context, listen: false);
    if (provider.state.incomingOffer != null) {
      _showIncomingCallDialog(provider.state.incomingCallerSocketId ?? 'Unknown Caller');
    }
  }

  void _showIncomingCallDialog(String callerId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Incoming Call'),
          content: Text('Call from $callerId'),
          actions: <Widget>[
            TextButton(
              child: const Text('Reject'),
              onPressed: () {
                Provider.of<CallProvider>(context, listen: false).rejectCall();
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('Accept'),
              onPressed: () {
                Navigator.of(context).pop();
                Provider.of<CallProvider>(context, listen: false).acceptCall();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => CallScreen(receiverUserId: callerId)),
                );
              },
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    Provider.of<CallProvider>(context, listen: false).removeListener(_handleIncomingCall);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Flutter Video Call App'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(40.0),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Text(
              'My User ID: $_myUserId',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Consumer<CallProvider>(
              builder: (context, provider, child) {
                return Text(
                  'Socket Status: ${provider.socket?.connected ?? false ? "Connected" : "Disconnected"}',
                  style: TextStyle(
                    color: provider.socket?.connected ?? false ? Colors.green : Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                );
              },
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: _users.length,
              itemBuilder: (context, index) {
                final userToCall = _users[index];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  elevation: 4,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    leading: const CircleAvatar(
                      backgroundColor: Colors.blueAccent,
                      child: Icon(Icons.person, color: Colors.white),
                    ),
                    title: Text(
                      userToCall['name']!,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    trailing: ElevatedButton.icon(
                      onPressed: () {
                        if (userToCall['id'] == _myUserId) {
                          Fluttertoast.showToast(msg: 'Cannot call yourself');
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => CallScreen(receiverUserId: userToCall['id']!),
                          ),
                        );
                      },
                      icon: const Icon(Icons.call),
                      label: const Text('Call'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}