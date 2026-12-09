import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application/screens/ecran_liste_journaux.dart';
import 'package:flutter_application/services/session_utilisateur.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Clé sous laquelle l'adresse du serveur est mémorisée sur le téléphone.
const _cleServeur = 'adresse_serveur';

class EcranLogin extends StatefulWidget {
  const EcranLogin({super.key, required this.baseUrl});

  final String baseUrl;

  @override
  State<EcranLogin> createState() => _EcranLoginState();
}

class _EcranLoginState extends State<EcranLogin> {
  static const _bleu = Habibo.bleu;
  static const _texte = Habibo.texte;
  static const _bordure = Habibo.bordure;
  static const _rouge = Habibo.rouge;
  static const _contour = Color(0xFF3A4048);
  static const _pointJaune = Color(0xFFFFD84D);

  // Lien « envoyer un ticket » : même demande que l'ancien « Mot de passe oublié ».
  late final TapGestureRecognizer _lienTicket = TapGestureRecognizer()
    ..onTap = () {
      if (!_connexionEnCours) _motDePasseOublie();
    };

  final _formKey = GlobalKey<FormState>();
  final _matriculeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _serveurController = TextEditingController();
  final _matriculeFocus = FocusNode();

  // Comptes de démonstration : matricule -> mot de passe pré-rempli.
  // À retirer après la soutenance.
  static const _comptesDemo = {
    'OPE001': 'Password',
    'INV001': 'password',
  };

  String? _erreur;
  bool _connexionEnCours = false;
  bool _masquerMotDePasse = true;

  // Champ « Serveur » caché : 3 appuis rapides dans le coin haut droit
  // l'affichent ou le masquent (réservé aux tests).
  bool _afficherServeur = false;
  int _appuisCoin = 0;
  DateTime? _dernierAppuiCoin;

  @override
  void initState() {
    super.initState();
    _chargerServeur();
  }

  @override
  void dispose() {
    _matriculeController.dispose();
    _passwordController.dispose();
    _serveurController.dispose();
    _matriculeFocus.dispose();
    _lienTicket.dispose();
    super.dispose();
  }

  /// Remet dans le champ la dernière adresse utilisée.
  Future<void> _chargerServeur() async {
    final preferences = await SharedPreferences.getInstance();
    final adresse = preferences.getString(_cleServeur);
    if (adresse != null && mounted) {
      _serveurController.text = adresse;
    }
  }

  /// Compte les appuis dans le coin : au 3e appui rapproché (moins d'une
  /// seconde entre deux), le champ Serveur apparaît ou disparaît.
  void _appuiCoinSecret() {
    final maintenant = DateTime.now();
    final dernier = _dernierAppuiCoin;
    if (dernier == null ||
        maintenant.difference(dernier) > const Duration(seconds: 1)) {
      _appuisCoin = 0;
    }
    _dernierAppuiCoin = maintenant;
    _appuisCoin++;

    if (_appuisCoin >= 3) {
      _appuisCoin = 0;
      HapticFeedback.selectionClick();
      setState(() => _afficherServeur = !_afficherServeur);
    }
  }

  /// "192.168.1.20" devient "http://192.168.1.20:8080".
  /// Champ vide : adresse par défaut de l'application.
  String _urlServeur() {
    var saisie = _serveurController.text.trim();
    while (saisie.endsWith('/')) {
      saisie = saisie.substring(0, saisie.length - 1);
    }
    if (saisie.isEmpty) return widget.baseUrl;
    if (!saisie.startsWith('http://') && !saisie.startsWith('https://')) {
      saisie = 'http://$saisie';
    }
    // Pas de port saisi : celui du backend Spring.
    final aUnPort = RegExp(r':\d+$').hasMatch(saisie);
    return aUnPort ? saisie : '$saisie:8080';
  }

  /// « Mot de passe oublié ? » : on demande le matricule, puis on prévient
  /// l'administrateur. Le serveur répond la même chose que le matricule existe ou non.
  Future<void> _motDePasseOublie() async {
    final matriculeOublie = TextEditingController(
      text: _matriculeController.text.trim(),
    );

    final matricule = await showDialog<String>(
      context: context,
      builder: (contexte) => AlertDialog(
        title: const Text('Mot de passe oublié'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'L’administrateur sera prévenu et vous donnera un nouveau '
              'mot de passe.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: matriculeOublie,
              autofocus: true,
              decoration: _decorationChamp(
                libelle: 'Matricule',
                hint: 'Votre matricule',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(contexte).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(contexte).pop(matriculeOublie.text.trim()),
            child: const Text('Prévenir l’administrateur'),
          ),
        ],
      ),
    );

    // Fenêtre fermée avec « Annuler » ou sans matricule : rien à envoyer.
    if (matricule == null || matricule.isEmpty) return;

    String message;
    try {
      final response = await http
          .post(
            Uri.parse('${_urlServeur()}/user/mot-de-passe-oublie'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'matricule': matricule}),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Erreur serveur');
      }
      message = 'Demande envoyée. L’administrateur va vous contacter.';
    } catch (_) {
      message =
          'Impossible de joindre le serveur. Vérifiez l’adresse du serveur.';
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _seConnecter() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _connexionEnCours = true;
      _erreur = null;
    });

    final baseUrl = _urlServeur();

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/user/login'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'matricule': _matriculeController.text.trim(),
              'password': _passwordController.text,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Matricule ou mot de passe incorrect.');
      }

      final donnees = jsonDecode(utf8.decode(response.bodyBytes));

      if (donnees is! Map<String, dynamic>) {
        throw const FormatException('Réponse inattendue du serveur.');
      }

      final token = donnees['token'] as String?;
      final utilisateur = donnees['user'] as Map<String, dynamic>?;
      final role = utilisateur?['role'] as String;
      final userId = (utilisateur?['id'] as num?)?.toInt();
      if (token == null || token.isEmpty) {
        throw const FormatException("Le serveur n'a pas renvoyé de token.");
      }
      if (userId == null) {
        throw const FormatException(
          "Le serveur n'a pas renvoyé l'utilisateur.",
        );
      }

      // L'adresse a répondu : on la mémorise pour le prochain lancement.
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_cleServeur, _serveurController.text.trim());

      if (!mounted) return;

      SessionUtilisateur.ouvrir(
        baseUrl: baseUrl,
        accessToken: token,
        userId: userId,
        nom: utilisateur?['username'] as String?,
        photo: utilisateur?['imageUser'] as String?,
      );

      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => EcranListeJournaux(
            baseUrl: baseUrl,
            accessToken: token,
            role: role,
            userId: userId,
            nomUtilisateur: utilisateur?['username'] as String?,
          ),
        ),
      );
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _erreur =
            'Le serveur ne répond pas ($baseUrl). Vérifiez l’adresse et que '
            'le téléphone est sur le même Wi-Fi que le PC.';
      });
    } on http.ClientException {
      if (!mounted) return;
      setState(() {
        _erreur =
            'Serveur injoignable ($baseUrl). Vérifiez l’adresse, le Wi-Fi et '
            'que le backend est lancé.';
      });
    } catch (erreur) {
      if (!mounted) return;

      setState(() {
        _erreur = erreur.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _connexionEnCours = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Fond blanc : icônes de la barre d'état en sombre.
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Stack( 
            children: [
              LayoutBuilder(
                builder: (context, contraintes) => SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: contraintes.maxHeight,
                        maxWidth: 430,
                      ),
                      child: IntrinsicHeight(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: 28),
                              Center(
                                child: Image.asset(
                                  'assets/images/logo_habibo.png',
                                  width: 84,
                                  cacheWidth: 300,
                                ),
                              ),
                              const SizedBox(height: 28),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: const BoxDecoration(
                                      color: _pointJaune,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  const Text(
                                    'Le meilleur pour vous.',
                                    style: TextStyle(
                                      color: _texte,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Center(
                                child: Image.asset(
                                  'assets/images/rack_habibo.png',
                                  height: 210,
                                  cacheHeight: 600,
                                  fit: BoxFit.contain,
                                ),
                              ),
                              const Spacer(),
                              RawAutocomplete<String>(
                                textEditingController: _matriculeController,
                                focusNode: _matriculeFocus,
                                optionsBuilder: (valeur) => _comptesDemo.keys
                                    .where(
                                      (m) => m.toLowerCase().contains(
                                        valeur.text.toLowerCase(),
                                      ),
                                    ),
                                onSelected: (matricule) {
                                  _passwordController.text =
                                      _comptesDemo[matricule] ?? '';
                                  FocusScope.of(context).unfocus();
                                },
                                optionsViewBuilder:
                                    (context, onSelected, options) => Align(
                                      alignment: Alignment.topLeft,
                                      child: Material(
                                        elevation: 4,
                                        borderRadius: BorderRadius.circular(12),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxHeight: 220,
                                            maxWidth: 366,
                                          ),
                                          child: ListView(
                                            padding: EdgeInsets.zero,
                                            shrinkWrap: true,
                                            children: [
                                              for (final m in options)
                                                ListTile(
                                                  dense: true,
                                                  title: Text(m),
                                                  onTap: () => onSelected(m),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                fieldViewBuilder:
                                    (context, controller, focusNode, _) =>
                                        TextFormField(
                                          controller: controller,
                                          focusNode: focusNode,
                                          enabled: !_connexionEnCours,
                                          textInputAction:
                                              TextInputAction.next,
                                          autofillHints: const [
                                            AutofillHints.username,
                                          ],
                                          style: const TextStyle(
                                            fontSize: 15,
                                            color: _texte,
                                          ),
                                          decoration: _decorationChamp(
                                            libelle: 'Matricule',
                                            hint: 'Ex. 10482',
                                          ),
                                          validator: (valeur) {
                                            if (valeur == null ||
                                                valeur.trim().isEmpty) {
                                              return 'Saisissez votre matricule.';
                                            }
                                            return null;
                                          },
                                        ),
                              ),
                              const SizedBox(height: 24),
                              TextFormField(
                                controller: _passwordController,
                                enabled: !_connexionEnCours,
                                obscureText: _masquerMotDePasse,
                                textInputAction: TextInputAction.done,
                                autofillHints: const [AutofillHints.password],
                                onFieldSubmitted: (_) => _seConnecter(),
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: _texte,
                                ),
                                decoration: _decorationChamp(
                                  libelle: 'Mot de passe',
                                  hint: '••••••••',
                                  suffixIcon: IconButton(
                                    tooltip: _masquerMotDePasse
                                        ? 'Afficher le mot de passe'
                                        : 'Masquer le mot de passe',
                                    onPressed: () {
                                      setState(() {
                                        _masquerMotDePasse =
                                            !_masquerMotDePasse;
                                      });
                                    },
                                    icon: Icon(
                                      _masquerMotDePasse
                                          ? LucideIcons.eyeOff
                                          : LucideIcons.eye,
                                      size: 18,
                                      color: _texte,
                                    ),
                                  ),
                                ),
                                validator: (valeur) {
                                  if (valeur == null || valeur.isEmpty) {
                                    return 'Saisissez votre mot de passe.';
                                  }
                                  return null;
                                },
                              ),
                              if (_erreur != null) ...[
                                const SizedBox(height: 16),
                                _messageErreur(_erreur!),
                              ],
                              const SizedBox(height: 32),
                              Center(
                                child: SizedBox(
                                  width: 212,
                                  height: 50,
                                  child: FilledButton(
                                    onPressed: _connexionEnCours
                                        ? null
                                        : _seConnecter,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _bleu,
                                      foregroundColor: Colors.white,
                                      disabledBackgroundColor: _bleu.withValues(
                                        alpha: 0.6,
                                      ),
                                      disabledForegroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    child: _connexionEnCours
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        // Style sur le texte : il garde la police du thème.
                                        : const Text(
                                            'S’identifier',
                                            style: TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 28),
                              Text.rich(
                                TextSpan(
                                  style: const TextStyle(
                                    color: _texte,
                                    fontSize: 12,
                                    height: 1.4,
                                    fontStyle: FontStyle.italic,
                                  ),
                                  children: [
                                    const TextSpan(
                                      text:
                                          'Pour toute cause d’oubli des identifiants '
                                          'il est exclusivement recommandé '
                                          'd’informer vos administrateurs, ',
                                    ),
                                    TextSpan(
                                      text: 'envoyer un ticket',
                                      style: const TextStyle(
                                        color: _bleu,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      recognizer: _lienTicket,
                                    ),
                                  ],
                                ),
                              ),
                              // Adresse du backend : cachée, voir _appuiCoinSecret.
                              // Même cachée, l'adresse mémorisée reste utilisée.
                              if (_afficherServeur) ...[
                                const SizedBox(height: 20),
                                TextFormField(
                                  controller: _serveurController,
                                  enabled: !_connexionEnCours,
                                  keyboardType: TextInputType.url,
                                  textInputAction: TextInputAction.done,
                                  autocorrect: false,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: _texte,
                                  ),
                                  decoration: _decorationChamp(
                                    libelle: 'Serveur',
                                    hint: 'IP du PC, ex. 192.168.1.20',
                                  ),
                                ),
                              ],
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Zone invisible du coin haut droit (3 appuis rapides).
              Positioned(
                top: 0,
                right: 0,
                width: 64,
                height: 64,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _appuiCoinSecret,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Champ à bord arrondi dont le libellé (en majuscules) coupe le trait du haut.
  InputDecoration _decorationChamp({
    required String libelle,
    required String hint,
    Widget? suffixIcon,
  }) {
    OutlineInputBorder bordure(Color couleur, {double epaisseur = 1}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: couleur, width: epaisseur),
      );
    }

    return InputDecoration(
      labelText: libelle.toUpperCase(),
      labelStyle: const TextStyle(
        color: _texte,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.6,
      ),
      floatingLabelStyle: const TextStyle(
        color: _texte,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.6,
      ),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF98A2AB)),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      enabledBorder: bordure(_contour),
      disabledBorder: bordure(_bordure),
      focusedBorder: bordure(_bleu, epaisseur: 1.5),
      errorBorder: bordure(_rouge),
      focusedErrorBorder: bordure(_rouge, epaisseur: 1.5),
      errorStyle: const TextStyle(color: _rouge, fontSize: 13),
    );
  }

  Widget _messageErreur(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFBECEC),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: _rouge, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: _rouge, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}
