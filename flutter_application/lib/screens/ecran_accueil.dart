import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_application/screens/ecran_login.dart';
import 'package:flutter_application/theme/habibo.dart';

/// Page de présentation affichée au lancement, avant la connexion.
class EcranAccueil extends StatefulWidget {
  const EcranAccueil({super.key, required this.baseUrl});

  final String baseUrl;

  @override
  State<EcranAccueil> createState() => _EcranAccueilState();
}

class _EcranAccueilState extends State<EcranAccueil> {
  static const _duree = Duration(milliseconds: 2500);

  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    _minuteur = Timer(_duree, _ouvrirLogin);
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  void _ouvrirLogin() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, _, _) => EcranLogin(baseUrl: widget.baseUrl),
        transitionsBuilder: (_, animation, _, enfant) =>
            FadeTransition(opacity: animation, child: enfant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Habibo.bleu,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/logo_habibo.png',
                  width: 190,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 72),
                const Text(
                  'Habibo Group est un acteur économique dans le secteur de '
                  "l'Agroalimentaire à Madagascar.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
