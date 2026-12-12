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
const String _cleServeur = 'adresse_serveur';

/// Écran de connexion : matricule + mot de passe.
///
/// C'est un StatefulWidget parce que l'écran change pendant qu'on l'utilise
/// (erreur affichée, chargement, mot de passe masqué ou non...).
class EcranLogin extends StatefulWidget {
  const EcranLogin({super.key, required this.baseUrl});

  /// Adresse du backend par défaut (utilisée si le champ Serveur est vide).
  final String baseUrl;

  @override
  State<EcranLogin> createState() => _EcranLoginState();
}

class _EcranLoginState extends State<EcranLogin> {
  // ---------------------------------------------------------------------------
  // Couleurs
  // ---------------------------------------------------------------------------
  static const Color _bleu = Habibo.bleu;
  static const Color _texte = Habibo.texte;
  static const Color _bordure = Habibo.bordure;
  static const Color _rouge = Habibo.rouge;
  static const Color _contour = Color(0xFF3A4048);
  static const Color _pointJaune = Color(0xFFFFD84D);

  // ---------------------------------------------------------------------------
  // Comptes de démonstration : matricule -> mot de passe pré-rempli.
  // À retirer après la soutenance.
  // ---------------------------------------------------------------------------
  static const Map<String, String> _comptesDemo = {
    'OPE001': 'Password',
    'INV001': 'password',
  };

  // ---------------------------------------------------------------------------
  // Ce que l'écran garde en mémoire
  // ---------------------------------------------------------------------------
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // Un controller permet de lire et de modifier le texte d'un champ.
  final TextEditingController _matriculeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _serveurController = TextEditingController();

  // Sert à savoir si le champ Matricule est sélectionné (pour les suggestions).
  final FocusNode _matriculeFocus = FocusNode();

  // Rend le lien « envoyer un ticket » cliquable.
  final TapGestureRecognizer _lienTicket = TapGestureRecognizer();

  String? _erreur; // message rouge sous le mot de passe (null = pas d'erreur)
  bool _connexionEnCours = false; // true pendant l'appel au serveur
  bool _masquerMotDePasse = true; // true = mot de passe caché

  // Champ « Serveur » caché : 3 appuis rapides dans le coin haut droit
  // l'affichent ou le masquent (réservé aux tests).
  bool _afficherServeur = false;
  int _appuisCoin = 0;
  DateTime? _dernierAppuiCoin;

  // ---------------------------------------------------------------------------
  // Vie de l'écran
  // ---------------------------------------------------------------------------

  /// Appelée une seule fois, quand l'écran est créé.
  @override
  void initState() {
    super.initState();
    _chargerServeur();
    _lienTicket.onTap = _cliquerSurLienTicket;
    // Quand le champ Matricule gagne ou perd la sélection, on redessine
    // l'écran pour afficher ou cacher la liste de suggestions.
    _matriculeFocus.addListener(_redessiner);
  }

  /// Appelée une seule fois, quand l'écran est fermé : on libère la mémoire.
  @override
  void dispose() {
    _matriculeController.dispose();
    _passwordController.dispose();
    _serveurController.dispose();
    _matriculeFocus.dispose();
    _lienTicket.dispose();
    super.dispose();
  }

  void _redessiner() {
    setState(() {});
  }

  /// Remet dans le champ Serveur la dernière adresse utilisée.
  Future<void> _chargerServeur() async {
    SharedPreferences preferences = await SharedPreferences.getInstance();
    String? adresse = preferences.getString(_cleServeur);
    if (adresse != null && mounted) {
      _serveurController.text = adresse;
    }
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  /// Compte les appuis dans le coin : au 3e appui rapproché (moins d'une
  /// seconde entre deux), le champ Serveur apparaît ou disparaît.
  void _appuiCoinSecret() {
    DateTime maintenant = DateTime.now();

    // Trop lent : on repart de zéro.
    if (_dernierAppuiCoin == null ||
        maintenant.difference(_dernierAppuiCoin!) > const Duration(seconds: 1)) {
      _appuisCoin = 0;
    }
    _dernierAppuiCoin = maintenant;
    _appuisCoin = _appuisCoin + 1;

    if (_appuisCoin >= 3) {
      _appuisCoin = 0;
      HapticFeedback.selectionClick();
      setState(() {
        _afficherServeur = !_afficherServeur;
      });
    }
  }

  /// "192.168.1.20" devient "http://192.168.1.20:8080".
  /// Champ vide : adresse par défaut de l'application.
  String _urlServeur() {
    String saisie = _serveurController.text.trim();

    // On enlève les "/" de la fin.
    while (saisie.endsWith('/')) {
      saisie = saisie.substring(0, saisie.length - 1);
    }

    if (saisie.isEmpty) {
      return widget.baseUrl;
    }

    if (!saisie.startsWith('http://') && !saisie.startsWith('https://')) {
      saisie = 'http://$saisie';
    }

    // Pas de port saisi : on ajoute celui du backend Spring.
    bool aUnPort = RegExp(r':\d+$').hasMatch(saisie);
    if (aUnPort) {
      return saisie;
    }
    return '$saisie:8080';
  }

  /// Clic sur une suggestion : remplit le matricule ET le mot de passe.
  void _choisirCompte(String matricule) {
    _matriculeController.text = matricule;
    _passwordController.text = _comptesDemo[matricule] ?? '';
    // On retire la sélection du champ : la liste disparaît.
    _matriculeFocus.unfocus();
  }

  void _cliquerSurLienTicket() {
    if (!_connexionEnCours) {
      _motDePasseOublie();
    }
  }

  /// « Mot de passe oublié ? » : on demande le matricule, puis on prévient
  /// l'administrateur. Le serveur répond la même chose que le matricule existe ou non.
  Future<void> _motDePasseOublie() async {
    TextEditingController champMatricule = TextEditingController(
      text: _matriculeController.text.trim(),
    );

    // La fenêtre renvoie le matricule saisi, ou null si on annule.
    String? matricule = await showDialog<String>(
      context: context,
      builder: (BuildContext contexte) {
        return AlertDialog(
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
                controller: champMatricule,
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
              onPressed: () {
                Navigator.of(contexte).pop();
              },
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(contexte).pop(champMatricule.text.trim());
              },
              child: const Text('Prévenir l’administrateur'),
            ),
          ],
        );
      },
    );

    // Annulé ou vide : rien à envoyer.
    if (matricule == null || matricule.isEmpty) {
      return;
    }

    String message = '';
    try {
      http.Response response = await http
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
    } catch (erreur) {
      message =
          'Impossible de joindre le serveur. Vérifiez l’adresse du serveur.';
    }

    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Clic sur « S'identifier » : envoie le matricule et le mot de passe au
  /// backend, récupère le token, puis ouvre la liste des journaux.
  Future<void> _seConnecter() async {
    // 1. Les champs sont-ils remplis ? (voir les validator des champs)
    bool formulaireValide = _formKey.currentState!.validate();
    if (!formulaireValide) {
      return;
    }

    // 2. On affiche le chargement et on efface l'ancienne erreur.
    setState(() {
      _connexionEnCours = true;
      _erreur = null;
    });

    String baseUrl = _urlServeur();

    try {
      // 3. Envoi de la requête POST /user/login.
      http.Response response = await http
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

      // 4. Le serveur a refusé (mauvais matricule ou mot de passe).
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Matricule ou mot de passe incorrect.');
      }

      // 5. On lit la réponse JSON : { token, user: { id, role, username, ... } }
      dynamic donnees = jsonDecode(utf8.decode(response.bodyBytes));
      if (donnees is! Map<String, dynamic>) {
        throw Exception('Réponse inattendue du serveur.');
      }

      String? token = donnees['token'];
      Map<String, dynamic>? utilisateur = donnees['user'];

      if (token == null || token.isEmpty) {
        throw Exception("Le serveur n'a pas renvoyé de token.");
      }
      if (utilisateur == null) {
        throw Exception("Le serveur n'a pas renvoyé l'utilisateur.");
      }

      int? userId = utilisateur['id'];
      String? role = utilisateur['role'];
      String? nom = utilisateur['username'];
      String? photo = utilisateur['imageUser'];

      if (userId == null || role == null) {
        throw Exception("Le serveur n'a pas renvoyé l'utilisateur.");
      }

      // 6. L'adresse a répondu : on la mémorise pour le prochain lancement.
      SharedPreferences preferences = await SharedPreferences.getInstance();
      await preferences.setString(_cleServeur, _serveurController.text.trim());

      // L'écran a pu être fermé pendant l'attente : on ne fait plus rien.
      if (!mounted) {
        return;
      }

      // 7. On garde en mémoire qui est connecté (voir SessionUtilisateur).
      SessionUtilisateur.ouvrir(
        baseUrl: baseUrl,
        accessToken: token,
        userId: userId,
        nom: nom,
        photo: photo,
      );

      // 8. On ouvre la liste des journaux. pushReplacement remplace l'écran
      // de connexion : le bouton retour ne le ramènera pas.
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (BuildContext contexte) {
            return EcranListeJournaux(
              baseUrl: baseUrl,
              accessToken: token,
              role: role,
              userId: userId,
              nomUtilisateur: nom,
            );
          },
        ),
      );
    } on TimeoutException {
      if (!mounted) {
        return;
      }
      setState(() {
        _erreur =
            'Le serveur ne répond pas ($baseUrl). Vérifiez l’adresse et que '
            'le téléphone est sur le même Wi-Fi que le PC.';
      });
    } on http.ClientException {
      if (!mounted) {
        return;
      }
      setState(() {
        _erreur =
            'Serveur injoignable ($baseUrl). Vérifiez l’adresse, le Wi-Fi et '
            'que le backend est lancé.';
      });
    } catch (erreur) {
      if (!mounted) {
        return;
      }
      setState(() {
        _erreur = erreur.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      // Dans tous les cas, on arrête le chargement.
      if (mounted) {
        setState(() {
          _connexionEnCours = false;
        });
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Validations des champs
  // ---------------------------------------------------------------------------

  /// Renvoie un message d'erreur, ou null si le champ est correct.
  String? _verifierMatricule(String? valeur) {
    if (valeur == null || valeur.trim().isEmpty) {
      return 'Saisissez votre matricule.';
    }
    return null;
  }

  String? _verifierMotDePasse(String? valeur) {
    if (valeur == null || valeur.isEmpty) {
      return 'Saisissez votre mot de passe.';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Écran
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // AnnotatedRegion : icônes sombres dans la barre d'état (fond blanc).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          // Stack : le coin secret se superpose au formulaire.
          child: Stack(
            children: [
              // SingleChildScrollView : l'écran défile quand le clavier
              // apparaît, donc pas d'erreur de débordement.
              SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32),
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
                      _slogan(),
                      const SizedBox(height: 36),
                      Center(
                        child: Image.asset(
                          'assets/images/rack_habibo.png',
                          height: 210,
                          cacheHeight: 600,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 36),
                      _champMatricule(),
                      _listeSuggestions(),
                      const SizedBox(height: 24),
                      _champMotDePasse(),
                      _zoneErreur(),
                      const SizedBox(height: 32),
                      _boutonConnexion(),
                      const SizedBox(height: 28),
                      _texteAide(),
                      _champServeur(),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
              _coinSecret(),
            ],
          ),
        ),
      ),
    );
  }

  /// Point jaune + « Le meilleur pour vous. »
  Widget _slogan() {
    return Row(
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
    );
  }

  Widget _champMatricule() {
    return TextFormField(
      controller: _matriculeController,
      focusNode: _matriculeFocus,
      enabled: !_connexionEnCours,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.username],
      // Dès qu'on tape, on redessine pour cacher les suggestions.
      onChanged: (String texte) {
        setState(() {});
      },
      style: const TextStyle(fontSize: 15, color: _texte),
      decoration: _decorationChamp(libelle: 'Matricule', hint: 'Ex. 10482'),
      validator: _verifierMatricule,
    );
  }

  /// Liste des comptes de démo, sous le champ Matricule.
  /// Visible seulement quand le champ est sélectionné et vide.
  Widget _listeSuggestions() {
    bool champSelectionne = _matriculeFocus.hasFocus;
    bool champVide = _matriculeController.text.isEmpty;

    if (!champSelectionne || !champVide) {
      return const SizedBox();
    }

    // Une ligne cliquable par compte de démo.
    List<Widget> lignes = [];
    for (String matricule in _comptesDemo.keys) {
      lignes.add(
        ListTile(
          dense: true,
          title: Text(matricule, style: const TextStyle(color: _texte)),
          onTap: () {
            _choisirCompte(matricule);
          },
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _bordure),
      ),
      child: Column(children: lignes),
    );
  }

  Widget _champMotDePasse() {
    return TextFormField(
      controller: _passwordController,
      enabled: !_connexionEnCours,
      obscureText: _masquerMotDePasse,
      textInputAction: TextInputAction.done,
      autofillHints: const [AutofillHints.password],
      onFieldSubmitted: (String texte) {
        _seConnecter();
      },
      style: const TextStyle(fontSize: 15, color: _texte),
      decoration: _decorationChamp(
        libelle: 'Mot de passe',
        hint: '••••••••',
        suffixIcon: _boutonOeil(),
      ),
      validator: _verifierMotDePasse,
    );
  }

  /// Petit œil pour afficher ou masquer le mot de passe.
  Widget _boutonOeil() {
    IconData icone = LucideIcons.eye;
    String infobulle = 'Masquer le mot de passe';

    if (_masquerMotDePasse) {
      icone = LucideIcons.eyeOff;
      infobulle = 'Afficher le mot de passe';
    }

    return IconButton(
      tooltip: infobulle,
      onPressed: () {
        setState(() {
          _masquerMotDePasse = !_masquerMotDePasse;
        });
      },
      icon: Icon(icone, size: 18, color: _texte),
    );
  }

  /// Message rouge d'erreur (rien tant qu'il n'y a pas d'erreur).
  Widget _zoneErreur() {
    if (_erreur == null) {
      return const SizedBox();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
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
                _erreur!,
                style: const TextStyle(color: _rouge, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _boutonConnexion() {
    // Pendant le chargement, le bouton est désactivé (onPressed = null).
    VoidCallback? action = _seConnecter;
    if (_connexionEnCours) {
      action = null;
    }

    return Center(
      child: SizedBox(
        width: 212,
        height: 50,
        child: FilledButton(
          onPressed: action,
          style: FilledButton.styleFrom(
            backgroundColor: _bleu,
            foregroundColor: Colors.white,
            disabledBackgroundColor: _bleu.withValues(alpha: 0.6),
            disabledForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: _contenuBouton(),
        ),
      ),
    );
  }

  /// Roue de chargement pendant la connexion, sinon le texte du bouton.
  Widget _contenuBouton() {
    if (_connexionEnCours) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    return const Text(
      'S’identifier',
      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    );
  }

  /// Texte d'aide en bas, avec le lien « envoyer un ticket ».
  Widget _texteAide() {
    return Text.rich(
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
            style: const TextStyle(color: _bleu, fontWeight: FontWeight.w500),
            recognizer: _lienTicket,
          ),
        ],
      ),
    );
  }

  /// Champ Serveur caché (voir _appuiCoinSecret). Même caché, l'adresse
  /// mémorisée reste utilisée pour se connecter.
  Widget _champServeur() {
    if (!_afficherServeur) {
      return const SizedBox();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: TextFormField(
        controller: _serveurController,
        enabled: !_connexionEnCours,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        autocorrect: false,
        style: const TextStyle(fontSize: 14, color: _texte),
        decoration: _decorationChamp(
          libelle: 'Serveur',
          hint: 'IP du PC, ex. 192.168.1.20',
        ),
      ),
    );
  }

  /// Zone invisible du coin haut droit : 3 appuis rapides = champ Serveur.
  Widget _coinSecret() {
    return Positioned(
      top: 0,
      right: 0,
      width: 64,
      height: 64,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _appuiCoinSecret,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Style des champs
  // ---------------------------------------------------------------------------

  /// Bord arrondi d'un champ, dans la couleur et l'épaisseur voulues.
  OutlineInputBorder _creerBordure(Color couleur, double epaisseur) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(20),
      borderSide: BorderSide(color: couleur, width: epaisseur),
    );
  }

  /// Apparence commune des champs : libellé en majuscules qui coupe le trait
  /// du haut, bords arrondis, bord bleu quand le champ est sélectionné.
  InputDecoration _decorationChamp({
    required String libelle,
    required String hint,
    Widget? suffixIcon,
  }) {
    TextStyle styleLibelle = const TextStyle(
      color: _texte,
      fontSize: 12,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.6,
    );

    return InputDecoration(
      labelText: libelle.toUpperCase(),
      labelStyle: styleLibelle,
      floatingLabelStyle: styleLibelle,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF98A2AB)),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      enabledBorder: _creerBordure(_contour, 1),
      disabledBorder: _creerBordure(_bordure, 1),
      focusedBorder: _creerBordure(_bleu, 1.5),
      errorBorder: _creerBordure(_rouge, 1),
      focusedErrorBorder: _creerBordure(_rouge, 1.5),
      errorStyle: const TextStyle(color: _rouge, fontSize: 13),
    );
  }
}
