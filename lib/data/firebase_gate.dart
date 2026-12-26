import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class FirebaseGate extends StatefulWidget {
  const FirebaseGate({super.key, required this.child});
  final Widget child;
  @override
  State<FirebaseGate> createState() => _FirebaseGateState();
}

class _FirebaseGateState extends State<FirebaseGate> {
  late Future<void> ready = connect();
  Future<void> connect() async {
    final app = await Firebase.initializeApp();
    if (app.options.projectId != 'minimalist-nm-onyx') {
      throw StateError('Unexpected Firebase project');
    }
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
    final auth = FirebaseAuth.instance;
    final existing = await auth.authStateChanges().first;
    final user = existing ?? (await auth.signInAnonymously()).user!;
    final owner = FirebaseFirestore.instance.collection('users').doc(user.uid);
    final snapshot = await owner.get(const GetOptions(source: Source.server));
    if (!snapshot.exists) {
      await owner.set({'createdAt': FieldValue.serverTimestamp()});
    }
    if (kDebugMode) {
      debugPrint(
        'Onyx session restored: ${existing != null}, owner record found: ${snapshot.exists}',
      );
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: ready,
    builder: (context, state) {
      if (state.connectionState == ConnectionState.done && !state.hasError) {
        return widget.child;
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: Scaffold(
          backgroundColor: Colors.black,
          body: Center(
            child: state.hasError
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Could not open your diary'),
                      TextButton(
                        onPressed: () => setState(() => ready = connect()),
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(color: Color(0xffd4fc80)),
          ),
        ),
      );
    },
  );
}
