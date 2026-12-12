import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application/models/journal_mouvement.dart';
import 'package:flutter_application/screens/ecran_choix_emplacement_inventaire.dart';
import 'package:flutter_application/screens/ecran_liste_commande.dart';
import 'package:flutter_application/screens/ecran_rangement.dart';
import 'package:flutter_application/screens/ecran_scan_session.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/bouton_profil.dart';
import 'package:flutter_application/widgets/carte_journal.dart';
import 'package:flutter_application/widgets/pastille_filtre.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Liste des journaux (entrées, sorties, inventaires) visibles par
/// l'utilisateur connecté. Un clic sur un journal ouvre l'écran adapté.
class EcranListeJournaux extends StatefulWidget {
  const EcranListeJournaux({
    super.key,
    required this.baseUrl,
    required this.accessToken,
    required this.role,
    required this.userId,
    this.nomUtilisateur,
  });

  final String baseUrl;
  final String accessToken; // jeton reçu au login, envoyé à chaque requête
  final String role; // OPERATEUR, INVENTORISTE...
  final int userId;
  final String? nomUtilisateur;

  @override
  State<EcranListeJournaux> createState() => _EcranListeJournauxState();
}

/// Les trois choix du filtre « Statut ».
enum _Statut { tous, enCours, valides }

class _EcranListeJournauxState extends State<EcranListeJournaux> {
  // ---------------------------------------------------------------------------
  // Textes affichés dans les filtres
  // ---------------------------------------------------------------------------
  static const Map<String, String> _libellesType = {
    'ENTREE': 'Entrée',
    'SORTIE': 'Sortie',
    'INVENTAIRE': 'Inventaire',
  };

  static const Map<_Statut, String> _libellesStatut = {
    _Statut.tous: 'Tous les statuts',
    _Statut.enCours: 'En cours',
    _Statut.valides: 'Validé',
  };

  // Hauteur de la barre de navigation flottante du bas : languette (22)
  // + barre (66) + marge (16). La liste garde cette place libre en bas.
  static const double _hauteurBarre = 104;

  // ---------------------------------------------------------------------------
  // Ce que l'écran garde en mémoire
  // ---------------------------------------------------------------------------
  final TextEditingController _rechercheController = TextEditingController();

  List<JournalMouvement> _journaux = []; // tous les journaux reçus du serveur
  String? _erreur; // message d'erreur (null = pas d'erreur)
  bool _chargement = true; // true pendant l'appel au serveur
  String? _type; // filtre Type (null = tous les types)
  _Statut _statut = _Statut.tous; // filtre Statut
  bool _recentsDabord = true; // sens du tri
  String _recherche = ''; // texte tapé dans la recherche

  // ---------------------------------------------------------------------------
  // Vie de l'écran
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    _chargerJournaux();
  }

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Chargement des journaux
  // ---------------------------------------------------------------------------

  /// Demande la liste au backend (GET /journaux-mouvements).
  Future<void> _chargerJournaux() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });

    try {
      // 1. Envoi de la requête, avec le jeton dans l'en-tête Authorization.
      Uri adresse = Uri.parse('${widget.baseUrl}/journaux-mouvements');
      http.Response response = await http.get(
        adresse,
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer ${widget.accessToken}',
        },
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Impossible de charger les journaux (${response.statusCode})',
        );
      }

      // 2. Le serveur renvoie une liste JSON.
      dynamic donnees = jsonDecode(utf8.decode(response.bodyBytes));
      if (donnees is! List) {
        throw Exception('Réponse inattendue du serveur');
      }

      // 3. On transforme chaque élément JSON en objet JournalMouvement,
      // en ne gardant que ceux que le rôle connecté a le droit de voir.
      String role = widget.role.trim().toUpperCase();
      List<JournalMouvement> journaux = [];
      for (dynamic element in donnees) {
        JournalMouvement journal = JournalMouvement.fromJson(
          element as Map<String, dynamic>,
        );
        if (_roleVoitLeJournal(role, journal)) {
          journaux.add(journal);
        }
      }

      // 4. Le plus récent d'abord (un journal n'a pas de date : on se sert de l'id).
      journaux.sort(_plusRecentEnPremier);

      if (!mounted) {
        return;
      }
      setState(() {
        _journaux = journaux;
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
          _chargement = false;
        });
      }
    }
  }

  /// Chaque rôle ne voit que ses types de journaux.
  bool _roleVoitLeJournal(String role, JournalMouvement journal) {
    if (role == 'INVENTORISTE') {
      return journal.type == 'INVENTAIRE';
    }
    if (role == 'OPERATEUR') {
      return journal.type == 'ENTREE' || journal.type == 'SORTIE';
    }
    return false;
  }

  /// Règle de tri : renvoie un nombre négatif si [a] doit passer avant [b].
  int _plusRecentEnPremier(JournalMouvement a, JournalMouvement b) {
    return b.id.compareTo(a.id);
  }

  // ---------------------------------------------------------------------------
  // Ouverture d'un journal
  // ---------------------------------------------------------------------------

  /// Clic sur un journal : on choisit l'écran selon son type et son statut.
  Future<void> _ouvrir(JournalMouvement journal) async {
    Widget prochainePage;

    if (journal.estARanger) {
      // Entrée déjà affectée : l'opérateur range la marchandise.
      prochainePage = EcranRangement(
        journalId: journal.id,
        referenceJournal: journal.reference,
        baseUrl: widget.baseUrl,
        accessToken: widget.accessToken,
      );
    } else if (journal.type == 'INVENTAIRE') {
      prochainePage = EcranChoixEmplacementInventaire(
        journalId: journal.id,
        referenceJournal: journal.reference,
        baseUrl: widget.baseUrl,
        accessToken: widget.accessToken,
      );
    } else if (journal.type == 'SORTIE') {
      prochainePage = EcranListeCommande(
        journalId: journal.id,
        baseUrl: widget.baseUrl,
        accessToken: widget.accessToken,
        userId: widget.userId,
      );
    } else {
      // Entrée en cours : l'opérateur scanne les produits.
      prochainePage = EcranScanSession(
        journalId: journal.id,
        referenceJournal: journal.reference,
        typeJournal: journal.typeMouvementJournal,
        baseUrl: widget.baseUrl,
        accessToken: widget.accessToken,
      );
    }

    // On attend le retour de l'écran ouvert, puis on recharge la liste
    // (le statut du journal a pu changer).
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (BuildContext contexte) {
          return prochainePage;
        },
      ),
    );

    if (mounted) {
      _chargerJournaux();
    }
  }

  // ---------------------------------------------------------------------------
  // Filtres, recherche et tri
  // ---------------------------------------------------------------------------

  /// Ce journal passe-t-il le filtre « Statut » ?
  bool _correspondAuStatut(JournalMouvement journal) {
    if (_statut == _Statut.enCours) {
      return journal.estOuvrable;
    }
    if (_statut == _Statut.valides) {
      return journal.estValide;
    }
    return true;
  }

  /// Le texte cherché se trouve-t-il dans la référence, le fournisseur ou le client ?
  bool _correspondALaRecherche(JournalMouvement journal, String texte) {
    if (texte.isEmpty) {
      return true;
    }

    List<String?> champs = [
      journal.reference,
      journal.fournisseur,
      journal.nomClient,
    ];
    for (String? champ in champs) {
      if (champ != null && champ.toLowerCase().contains(texte)) {
        return true;
      }
    }
    return false;
  }

  /// La liste à afficher : les journaux qui passent tous les filtres.
  List<JournalMouvement> _journauxAffiches() {
    String texte = _recherche.trim().toLowerCase();

    List<JournalMouvement> liste = [];
    for (JournalMouvement journal in _journaux) {
      if (_type != null && journal.type != _type) {
        continue; // « continue » : on passe au journal suivant
      }
      if (!_correspondAuStatut(journal)) {
        continue;
      }
      if (!_correspondALaRecherche(journal, texte)) {
        continue;
      }
      liste.add(journal);
    }

    if (_recentsDabord) {
      return liste;
    }
    return liste.reversed.toList();
  }

  /// Types réellement présents dans la liste (selon le rôle connecté).
  List<String> _typesDisponibles() {
    List<String> types = [];
    for (JournalMouvement journal in _journaux) {
      if (!types.contains(journal.type)) {
        types.add(journal.type);
      }
    }
    types.sort();
    return types;
  }

  bool _aucunFiltre() {
    return _type == null && _statut == _Statut.tous;
  }

  void _reinitialiserFiltres() {
    setState(() {
      _type = null;
      _statut = _Statut.tous;
    });
  }

  void _choisirType(String? type) {
    setState(() {
      _type = type;
    });
  }

  void _choisirStatut(_Statut statut) {
    setState(() {
      _statut = statut;
    });
  }

  void _inverserTri() {
    setState(() {
      _recentsDabord = !_recentsDabord;
    });
  }

  void _changerRecherche(String texte) {
    setState(() {
      _recherche = texte;
    });
  }

  void _effacerRecherche() {
    _rechercheController.clear();
    setState(() {
      _recherche = '';
    });
  }

  /// La barre du bas ne change pas d'écran ici : on ne fait rien.
  void _surSelectionOnglet(OngletNavigation onglet) {}

  // ---------------------------------------------------------------------------
  // Écran
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    List<JournalMouvement> journaux = _journauxAffiches();

    // Place libre en bas de la liste, pour qu'elle ne soit pas cachée par la
    // barre flottante (+ la zone de sécurité du téléphone, + une marge).
    double espaceBas = _hauteurBarre + MediaQuery.of(context).padding.bottom + 24;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        // La liste passe sous la barre flottante.
        extendBody: true,
        bottomNavigationBar: BarreNavigation(
          actif: OngletNavigation.commandes,
          onSelection: _surSelectionOnglet,
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _entete(),
              const SizedBox(height: 28),
              // Expanded : le panneau prend toute la place restante.
              Expanded(child: _panneau(journaux, espaceBas)),
            ],
          ),
        ),
      ),
    );
  }

  /// Haut de l'écran : nom du groupe, profil, titre et sous-titre.
  Widget _entete() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(Habibo.marge, 16, Habibo.marge, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'HABIBO GROUP',
                style: TextStyle(
                  color: Habibo.texte,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              BoutonProfil(taille: 38, plein: true),
            ],
          ),
          SizedBox(height: 16),
          Text(
            'LISTE DES JOURNAUX',
            style: TextStyle(
              color: Habibo.texte,
              fontSize: 22,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.3,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Consultez, contrôlez et poursuivez les journaux de l’entrepôt.',
            style: TextStyle(color: Habibo.texte, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// Grand panneau bleu pâle aux angles du haut arrondis, qui contient la liste.
  Widget _panneau(List<JournalMouvement> journaux, double espaceBas) {
    // Tout ce qui défile : titre, recherche, filtres, puis les journaux.
    List<Widget> elements = [
      _barreTitre(),
      const SizedBox(height: 24),
      _ligneRecherche(journaux.length),
      const SizedBox(height: 14),
      _filtres(),
      const SizedBox(height: 16),
    ];
    elements.addAll(_contenu(journaux));

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      clipBehavior: Clip.antiAlias,
      // RefreshIndicator : tirer la liste vers le bas la recharge.
      child: RefreshIndicator(
        color: Habibo.bleu,
        onRefresh: _chargerJournaux,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 24, 20, espaceBas),
          children: elements,
        ),
      ),
    );
  }

  /// Ligne « filtre / DISPONIBLES / tri ».
  Widget _barreTitre() {
    // Le bouton des filtres est désactivé (null) quand il n'y a aucun filtre.
    VoidCallback? actionFiltres = _reinitialiserFiltres;
    if (_aucunFiltre()) {
      actionFiltres = null;
    }

    // L'icône et l'infobulle du tri dépendent du sens actuel.
    IconData iconeTri = LucideIcons.arrowUpRight;
    String infobulleTri = 'Afficher les plus anciens d’abord';
    if (!_recentsDabord) {
      iconeTri = LucideIcons.arrowDownRight;
      infobulleTri = 'Afficher les plus récents d’abord';
    }

    return Row(
      children: [
        IconButton(
          tooltip: 'Réinitialiser les filtres',
          onPressed: actionFiltres,
          icon: const Icon(LucideIcons.listFilter, size: 26),
          color: Habibo.texte,
          disabledColor: Habibo.texte,
        ),
        const Expanded(
          child: Text(
            'DISPONIBLES',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Habibo.texte,
              fontSize: 18,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        IconButton(
          tooltip: infobulleTri,
          onPressed: _inverserTri,
          icon: Icon(iconeTri, size: 26),
          color: Habibo.texte,
        ),
      ],
    );
  }

  /// Champ de recherche + nombre de journaux affichés.
  Widget _ligneRecherche(int nombre) {
    // La croix pour effacer n'apparaît que s'il y a du texte.
    Widget? boutonEffacer;
    if (_recherche.isNotEmpty) {
      boutonEffacer = IconButton(
        tooltip: 'Effacer',
        onPressed: _effacerRecherche,
        icon: const Icon(
          LucideIcons.x,
          size: 16,
          color: Habibo.texteSecondaire,
        ),
      );
    }

    // « journal » au singulier, « journaux » au pluriel.
    String mot = 'journal';
    if (nombre > 1) {
      mot = 'journaux';
    }

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 38,
            child: TextField(
              controller: _rechercheController,
              onChanged: _changerRecherche,
              textInputAction: TextInputAction.search,
              style: const TextStyle(color: Habibo.texte, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Rechercher un journal',
                hintStyle: const TextStyle(
                  color: Habibo.texteDiscret,
                  fontSize: 13,
                ),
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: 16,
                  color: Habibo.texteDiscret,
                ),
                suffixIcon: boutonEffacer,
                filled: true,
                fillColor: const Color(0xFFD9E5F2),
                contentPadding: EdgeInsets.zero,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(19),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$nombre $mot',
          style: const TextStyle(color: Habibo.texte, fontSize: 12),
        ),
      ],
    );
  }

  /// Les trois pastilles : « Tous », « Type » (menu) et « Statut » (menu).
  Widget _filtres() {
    // Texte de la pastille Type : « Type », ou le type choisi.
    String libelleType = 'Type';
    if (_type != null) {
      libelleType = _libellesType[_type] ?? _type!;
    }

    // Texte de la pastille Statut : « Statut », ou le statut choisi.
    String libelleStatut = 'Statut';
    if (_statut != _Statut.tous) {
      libelleStatut = _libellesStatut[_statut]!;
    }

    return Row(
      children: [
        PastilleFiltre(
          libelle: 'Tous',
          actif: _aucunFiltre(),
          onTap: _reinitialiserFiltres,
        ),
        const SizedBox(width: 8),
        PopupMenuButton<String?>(
          tooltip: 'Filtrer par type',
          color: Colors.white,
          onSelected: _choisirType,
          itemBuilder: _lignesMenuType,
          child: PastilleFiltre(
            libelle: libelleType,
            actif: false,
            surligne: _type != null,
            menu: true,
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<_Statut>(
          tooltip: 'Filtrer par statut',
          color: Colors.white,
          onSelected: _choisirStatut,
          itemBuilder: _lignesMenuStatut,
          child: PastilleFiltre(
            libelle: libelleStatut,
            actif: false,
            surligne: _statut != _Statut.tous,
            menu: true,
          ),
        ),
      ],
    );
  }

  /// Les lignes du menu « Type » : « Tous les types » + un choix par type présent.
  List<PopupMenuEntry<String?>> _lignesMenuType(BuildContext contexte) {
    List<PopupMenuEntry<String?>> lignes = [
      const PopupMenuItem<String?>(value: null, child: Text('Tous les types')),
    ];

    for (String type in _typesDisponibles()) {
      lignes.add(
        PopupMenuItem<String?>(
          value: type,
          child: Text(_libellesType[type] ?? type),
        ),
      );
    }
    return lignes;
  }

  /// Les lignes du menu « Statut » : une par choix possible.
  List<PopupMenuEntry<_Statut>> _lignesMenuStatut(BuildContext contexte) {
    List<PopupMenuEntry<_Statut>> lignes = [];

    for (_Statut statut in _Statut.values) {
      lignes.add(
        PopupMenuItem<_Statut>(
          value: statut,
          child: Text(_libellesStatut[statut]!),
        ),
      );
    }
    return lignes;
  }

  // ---------------------------------------------------------------------------
  // Contenu sous les filtres : chargement, erreur, liste vide ou liste
  // ---------------------------------------------------------------------------

  List<Widget> _contenu(List<JournalMouvement> journaux) {
    // 1. Premier chargement : roue de chargement.
    if (_chargement && _journaux.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator(color: Habibo.bleu)),
        ),
      ];
    }

    // 2. Erreur : message rouge + bouton pour réessayer.
    if (_erreur != null) {
      return [
        _message(_erreur!, couleur: Habibo.rouge),
        Center(
          child: TextButton(
            onPressed: _chargerJournaux,
            style: TextButton.styleFrom(foregroundColor: Habibo.bleu),
            child: const Text('Réessayer'),
          ),
        ),
      ];
    }

    // 3. Rien à afficher.
    if (journaux.isEmpty) {
      String texte = 'Aucun résultat.';
      if (_journaux.isEmpty) {
        texte = 'Aucun journal pour le moment.';
      }
      return [_message(texte)];
    }

    // 4. La liste des journaux (le dessin des cartes est dans carte_journal.dart).
    return [GroupeJournaux(journaux: journaux, onOuvrir: _ouvrir)];
  }

  Widget _message(String texte, {Color couleur = Habibo.texteSecondaire}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 40, 0, 8),
      child: Text(
        texte,
        textAlign: TextAlign.center,
        style: TextStyle(color: couleur, fontSize: 15),
      ),
    );
  }
}
