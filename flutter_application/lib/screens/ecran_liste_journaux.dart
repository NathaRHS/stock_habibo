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
  final String accessToken;
  final String role;
  final int userId;
  final String? nomUtilisateur;

  @override
  State<EcranListeJournaux> createState() => _EcranListeJournauxState();
}

enum _Statut { tous, enCours, valides }

class _EcranListeJournauxState extends State<EcranListeJournaux> {
  static const _libellesType = {
    'ENTREE': 'Entrée',
    'SORTIE': 'Sortie',
    'INVENTAIRE': 'Inventaire',
  };
  static const _libellesStatut = {
    _Statut.tous: 'Tous les statuts',
    _Statut.enCours: 'En cours',
    _Statut.valides: 'Validé',
  };

  final _rechercheController = TextEditingController();

  List<JournalMouvement> _journaux = [];
  String? _erreur;
  bool _chargement = true;
  String? _type; // null = tous les types
  _Statut _statut = _Statut.tous;
  bool _recentsDabord = true;
  String _recherche = '';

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

  Future<void> _chargerJournaux() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });

    try {
      final uri = Uri.parse('${widget.baseUrl}/journaux-mouvements');
      final response = await http.get(
        uri,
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

      final donnees = jsonDecode(utf8.decode(response.bodyBytes));

      if (donnees is! List) {
        throw const FormatException('Réponse inattendue du serveur');
      }

      final role = widget.role.trim().toUpperCase();
      final journaux =
          donnees
              .map(
                (element) =>
                    JournalMouvement.fromJson(element as Map<String, dynamic>),
              )
              // Chaque rôle ne voit que ses types de journaux.
              .where((journal) {
                if (role == 'INVENTORISTE') return journal.type == 'INVENTAIRE';
                if (role == 'OPERATEUR') {
                  return journal.type == 'ENTREE' || journal.type == 'SORTIE';
                }
                return false;
              })
              .toList()
            // Pas de date sur un journal : le plus récent est celui au plus grand id.
            ..sort((a, b) => b.id.compareTo(a.id));

      if (!mounted) return;

      setState(() {
        _journaux = journaux;
      });
    } catch (erreur) {
      if (!mounted) return;

      setState(() {
        _erreur = erreur.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _chargement = false;
        });
      }
    }
  }

  Future<void> _ouvrir(JournalMouvement journal) async {
    final Widget prochainePage;

    if (journal.estARanger) {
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
      prochainePage = EcranScanSession(
        journalId: journal.id,
        referenceJournal: journal.reference,
        typeJournal: journal.typeMouvementJournal,
        baseUrl: widget.baseUrl,
        accessToken: widget.accessToken,
      );
    }

    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => prochainePage));

    if (mounted) _chargerJournaux();
  }

  bool _correspondAuStatut(JournalMouvement journal) {
    switch (_statut) {
      case _Statut.tous:
        return true;
      case _Statut.enCours:
        return journal.estOuvrable;
      case _Statut.valides:
        return journal.estValide;
    }
  }

  /// Types réellement présents dans la liste (selon le rôle connecté).
  List<String> get _typesDisponibles =>
      _journaux.map((journal) => journal.type).toSet().toList()..sort();

  bool get _aucunFiltre => _type == null && _statut == _Statut.tous;

  List<JournalMouvement> get _journauxAffiches {
    final texte = _recherche.trim().toLowerCase();

    final liste = _journaux.where((journal) {
      if (_type != null && journal.type != _type) return false;
      if (!_correspondAuStatut(journal)) return false;
      if (texte.isEmpty) return true;
      return [
        journal.reference,
        journal.fournisseur,
        journal.nomClient,
      ].any((valeur) => valeur != null && valeur.toLowerCase().contains(texte));
    }).toList();

    return _recentsDabord ? liste : liste.reversed.toList();
  }

  void _reinitialiserFiltres() {
    setState(() {
      _type = null;
      _statut = _Statut.tous;
    });
  }

  @override
  Widget build(BuildContext context) {
    final journaux = _journauxAffiches;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        // La liste passe sous la barre flottante.
        extendBody: true,
        bottomNavigationBar: BarreNavigation(
          actif: OngletNavigation.commandes,
          onSelection: (_) {},
        ),
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _entete(),
              const SizedBox(height: 28),
              Expanded(
                child: Builder(
                  builder: (contexteCorps) => _panneau(
                    journaux,
                    MediaQuery.paddingOf(contexteCorps).bottom,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entete() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Habibo.marge, 16, Habibo.marge, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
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
          const SizedBox(height: 16),
          const Text(
            'LISTE DES JOURNAUX',
            style: TextStyle(
              color: Habibo.texte,
              fontSize: 22,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Consultez, contrôlez et poursuivez les journaux de l’entrepôt.',
            style: TextStyle(color: Habibo.texte, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// Grand panneau bleu pâle aux angles du haut arrondis, qui contient la liste.
  Widget _panneau(List<JournalMouvement> journaux, double bas) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      clipBehavior: Clip.antiAlias,
      child: RefreshIndicator(
        color: Habibo.bleu,
        onRefresh: _chargerJournaux,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Le bas laisse la place à la barre de navigation flottante.
          padding: EdgeInsets.fromLTRB(20, 24, 20, bas + 24),
          children: [
            _barreTitre(),
            const SizedBox(height: 24),
            _ligneRecherche(journaux.length),
            const SizedBox(height: 14),
            _filtres(),
            const SizedBox(height: 16),
            ..._contenu(journaux),
          ],
        ),
      ),
    );
  }

  Widget _barreTitre() {
    return Row(
      children: [
        IconButton(
          tooltip: 'Réinitialiser les filtres',
          onPressed: _aucunFiltre ? null : _reinitialiserFiltres,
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
          tooltip: _recentsDabord
              ? 'Afficher les plus anciens d’abord'
              : 'Afficher les plus récents d’abord',
          onPressed: () => setState(() => _recentsDabord = !_recentsDabord),
          icon: Icon(
            _recentsDabord
                ? LucideIcons.arrowUpRight
                : LucideIcons.arrowDownRight,
            size: 26,
          ),
          color: Habibo.texte,
        ),
      ],
    );
  }

  Widget _ligneRecherche(int nombre) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 38,
            child: TextField(
              controller: _rechercheController,
              onChanged: (valeur) => setState(() => _recherche = valeur),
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
                suffixIcon: _recherche.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Effacer',
                        onPressed: () {
                          _rechercheController.clear();
                          setState(() => _recherche = '');
                        },
                        icon: const Icon(
                          LucideIcons.x,
                          size: 16,
                          color: Habibo.texteSecondaire,
                        ),
                      ),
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
          '$nombre ${nombre > 1 ? 'journaux' : 'journal'}',
          style: const TextStyle(color: Habibo.texte, fontSize: 12),
        ),
      ],
    );
  }

  Widget _filtres() {
    final types = _typesDisponibles;

    return Row(
      children: [
        PastilleFiltre(
          libelle: 'Tous',
          actif: _aucunFiltre,
          onTap: _reinitialiserFiltres,
        ),
        const SizedBox(width: 8),
        PopupMenuButton<String?>(
          tooltip: 'Filtrer par type',
          color: Colors.white,
          onSelected: (valeur) => setState(() => _type = valeur),
          itemBuilder: (_) => [
            const PopupMenuItem<String?>(
              value: null,
              child: Text('Tous les types'),
            ),
            for (final type in types)
              PopupMenuItem<String?>(
                value: type,
                child: Text(_libellesType[type] ?? type),
              ),
          ],
          child: PastilleFiltre(
            libelle: _type == null ? 'Type' : (_libellesType[_type] ?? _type!),
            actif: false,
            surligne: _type != null,
            menu: true,
          ),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<_Statut>(
          tooltip: 'Filtrer par statut',
          color: Colors.white,
          onSelected: (valeur) => setState(() => _statut = valeur),
          itemBuilder: (_) => [
            for (final statut in _Statut.values)
              PopupMenuItem<_Statut>(
                value: statut,
                child: Text(_libellesStatut[statut]!),
              ),
          ],
          child: PastilleFiltre(
            libelle: _statut == _Statut.tous
                ? 'Statut'
                : _libellesStatut[_statut]!,
            actif: false,
            surligne: _statut != _Statut.tous,
            menu: true,
          ),
        ),
      ],
    );
  }

  List<Widget> _contenu(List<JournalMouvement> journaux) {
    if (_chargement && _journaux.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator(color: Habibo.bleu)),
        ),
      ];
    }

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

    if (journaux.isEmpty) {
      return [
        _message(
          _journaux.isEmpty
              ? 'Aucun journal pour le moment.'
              : 'Aucun résultat.',
        ),
      ];
    }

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
