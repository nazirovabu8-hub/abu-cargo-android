import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n.dart';
import '../core/models.dart';
import '../core/push.dart';
import '../core/repo.dart';
import 'client/client_home.dart';
import 'login.dart';
import 'profile_setup.dart';
import 'staff/staff_home.dart';

/// Decides which screen to show: login → profile setup → client app / staff panel.
class Gate extends StatelessWidget {
  const Gate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) return const Loading();
        if (snap.data == null) return const LoginScreen();
        return _ProfileGate(key: ValueKey(snap.data!.uid));
      },
    );
  }
}

class _ProfileGate extends StatefulWidget {
  const _ProfileGate({super.key});
  @override
  State<_ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<_ProfileGate> {
  late final Stream<AppUser?> _me = Repo.i.watchMe();
  bool _pushDone = false;
  bool _clientView = false;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppUser?>(
      stream: _me,
      builder: (context, snap) {
        if (snap.hasError) return ErrorView('${snap.error}');
        if (!snap.hasData && snap.connectionState == ConnectionState.waiting) return const Loading();
        final me = snap.data;
        if (me == null) return const ProfileSetupScreen();
        if (!_pushDone) {
          _pushDone = true;
          registerPush(null);
          if (me.lang != Lang.instance.value) Lang.instance.set(me.lang);
        }
        if (me.isStaff && !_clientView) {
          return StaffHome(me: me, onClientView: () => setState(() => _clientView = true));
        }
        return ClientHome(
          me: me,
          onStaffView: me.isStaff ? () => setState(() => _clientView = false) : null,
        );
      },
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class ErrorView extends StatelessWidget {
  final String message;
  const ErrorView(this.message, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${tr('error')}: $message', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: () => FirebaseAuth.instance.signOut(), child: Text(tr('logout'))),
            ]),
          ),
        ),
      );
}
