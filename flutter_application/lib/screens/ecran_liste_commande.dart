import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application/models/commande.dart';
import 'package:flutter_application/models/meilleur_emplacement.dart';
import 'package:flutter_application/screens/ecran_insertion_sortie.dart';
import 'package:flutter_application/screens/ecran_parcours_picking_maquette.dart';
import 'package:flutter_application/services/picking_service.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/bouton_profil.dart';
import 'package:flutter_application/widgets/bouton_retour.dart';
import 'package:flutter_application/widgets/pastille_filtre.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';

class EcranListeCommande extends StatefulWidget {
  const EcranListeCommande({
    super.key,
    required this.journalId,
    required this.baseUrl,
    required this.accessToken,
    required this.userId,
  });
  final int journalId;
  final String baseUrl;
  final String accessToken;
  final int userId;

  @override
  State<EcranListeCommande> createState() => EcranListeCommandeState();
}

class EcranListeCommandeState extends State<EcranListeCommande> {
  /// Au-delà de cette quantité, une commande est « grosse ».
  static const _seuilGrosseCommande = 10;

  List<Commande> _commandes = [];
  String? _erreur;
  bool _chargement = true;
  bool _grossesSeulement = false;

  /// Commande dont on cherche les emplacements (le bouton affiche un chargement).
  int? _commandeEnChargement;

  final _rechercheController = TextEditingController();
  String _recherche = '';

  /// Parcours de picking : à générer, en cours de génération, ou prêt.
  _EtatParcours _parcours = _EtatParcours.aGenerer;

  @override
  void dispose() {
    _rechercheController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _chargerCommandes();
  }

  Future<void> _chargerCommandes() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });

    try {
      final uri = Uri.parse('${widget.baseUrl}/commande/${widget.journalId}');
      final response = await http.get(
        uri,
        headers: {
          'accept': "application/json",
          'Authorization': 'Bearer ${widget.accessToken}',
        },
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Impossible de charger les commandes (${response.statusCode})',
        );
      }
      final donnees = jsonDecode(utf8.decode(response.bodyBytes));

      if (donnees is! Map<String, dynamic>) {
        throw const FormatException('Réponse inattendue du serveur');
      }

      final listeCommandes = donnees['commandes'];

      if (listeCommandes is! List) {
        throw const FormatException('Liste des commandes absente');
      }

      final commandes = listeCommandes
          .map(
            (commande) => Commande.fromJson(commande as Map<String, dynamic>),
          )
          .toList();

      if (!mounted) return;

      setState(() {
        _commandes = commandes;
      });
    } catch (erreur) {
      if (!mounted) return;
      setState(() {
        _erreur = erreur.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  Future<List<MeilleurEmplacement>> _chargerMeilleurEmplacement(
    int commandeId,
  ) async {
    final uri = Uri.parse(
      '${widget.baseUrl}/commande/proposerEmplacement/$commandeId',
    );

    final response = await http.get(
      uri,
      headers: {
        'accept': 'application/json',
        'Authorization': 'Bearer ${widget.accessToken}',
      },
    );

    if (response.statusCode != 200) {
      throw Exception(
        'Impossible de charger les emplacements (${response.statusCode})',
      );
    }

    final donnees = jsonDecode(utf8.decode(response.bodyBytes));

    if (donnees is! List) {
      throw const FormatException('Liste des emplacements attendue');
    }

    return donnees
        .map(
          (element) =>
              MeilleurEmplacement.fromJson(element as Map<String, dynamic>),
        )
        .toList();
  }

  bool _estGrosse(Commande commande) =>
      commande.quantiteDemande > _seuilGrosseCommande;

  List<Commande> get _commandesAffichees {
    final texte = _recherche.trim().toLowerCase();
    // Parcours prêt : toutes ses commandes, sans filtre.
    if (_parcours == _EtatParcours.pret) return _commandes;
    return _commandes.where((commande) {
      if (_grossesSeulement && !_estGrosse(commande)) return false;
      return texte.isEmpty || commande.nomArticle.toLowerCase().contains(texte);
    }).toList();
  }

  // ------------------------------------------------------------------
  // Actions
  // ------------------------------------------------------------------

  /// Prépare le meilleur parcours (ou reprend celui déjà généré), puis
  /// propose « Commencer ».
  Future<void> _genererParcours() async {
    setState(() => _parcours = _EtatParcours.generation);
    final service = PickingService(
      baseUrl: widget.baseUrl,
      accessToken: widget.accessToken,
    );

    try {
      final actif = await service.chargerParcoursActif(
        journalId: widget.journalId,
      );
      if (actif == null) {
        await service.genererMeilleurParcours(
          journalId: widget.journalId,
          userId: widget.userId,
          rackDepartId: 1,
        );
      }
      if (!mounted) return;
      setState(() => _parcours = _EtatParcours.pret);
    } catch (erreur) {
      if (!mounted) return;
      setState(() => _parcours = _EtatParcours.aGenerer);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(erreur.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  void _ouvrirParcours() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EcranParcoursPickingMaquette(
          baseUrl: widget.baseUrl,
          accessToken: widget.accessToken,
          journalId: widget.journalId,
          userId: widget.userId,
        ),
      ),
    );
  }

  /// Cherche les meilleurs emplacements d'une commande, puis les affiche.
  Future<void> _consulterEmplacements(Commande commande) async {
    setState(() => _commandeEnChargement = commande.idCommande);

    try {
      final emplacements = await _chargerMeilleurEmplacement(
        commande.idCommande,
      );
      if (!mounted) return;
      setState(() => _commandeEnChargement = null);

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (contexteFeuille) =>
            _feuilleEmplacements(contexteFeuille, commande, emplacements),
      );
    } catch (erreur) {
      if (!mounted) return;
      setState(() => _commandeEnChargement = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(erreur.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  void _ouvrirInsertion(Commande commande, MeilleurEmplacement emplacement) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EcranInsertionSortie(
          baseUrl: widget.baseUrl,
          idEmplacement: emplacement.emplacementId,
          idCommande: commande.idCommande,
          journalId: widget.journalId,
          articleId: commande.idArticle,
          nomArticle: commande.nomArticle,
          nomRack: emplacement.nomRack,
          nomEmplacement: emplacement.nomEmplacement,
          quantiteMaximale: emplacement.quantiteAPrelever,
          dlc: emplacement.dlc,
        ),
      ),
    );
  }

  // ------------------------------------------------------------------
  // Affichage : même hiérarchie que la liste des journaux
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final commandes = _commandesAffichees;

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
                    commandes,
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
    final nombre = _commandes.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Habibo.marge, 16, Habibo.marge, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              BoutonRetour(),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'HABIBO GROUP',
                  style: TextStyle(
                    color: Habibo.texte,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              BoutonProfil(taille: 38, plein: true),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'COMMANDES',
            style: TextStyle(
              color: Habibo.texte,
              fontSize: 22,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _chargement
                ? 'Chargement…'
                : '$nombre commande${nombre > 1 ? 's' : ''} à préparer.',
            style: const TextStyle(color: Habibo.texte, fontSize: 12),
          ),
          if (_commandes.isNotEmpty) ...[
            const SizedBox(height: 20),
            _boutonsParcours(),
          ],
        ],
      ),
    );
  }

  /// « Générer » → « Génération… » → « Commencer » (et « Annuler »).
  Widget _boutonsParcours() {
    final generation = _parcours == _EtatParcours.generation;
    final pret = _parcours == _EtatParcours.pret;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Habibo.bleu.withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: SizedBox(
            width: 168,
            height: 32,
            child: FilledButton.icon(
              onPressed: generation
                  ? null
                  : pret
                  ? _ouvrirParcours
                  : _genererParcours,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Habibo.bleu,
                disabledBackgroundColor: Colors.white,
                disabledForegroundColor: Habibo.bleu,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: const Icon(LucideIcons.sparkles, size: 16),
              label: Text(
                generation
                    ? 'Génération…'
                    : pret
                    ? 'Commencer'
                    : 'Générer le parcours',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        if (pret) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: 168,
            height: 32,
            child: FilledButton(
              onPressed: () =>
                  setState(() => _parcours = _EtatParcours.aGenerer),
              style: FilledButton.styleFrom(
                backgroundColor: Habibo.neutreDoux,
                foregroundColor: Habibo.texte,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'Annuler',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Grand panneau bleu pâle aux angles du haut arrondis, qui contient la liste.
  Widget _panneau(List<Commande> commandes, double bas) {
    final pret = _parcours == _EtatParcours.pret;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      clipBehavior: Clip.antiAlias,
      child: RefreshIndicator(
        color: Habibo.bleu,
        onRefresh: _chargerCommandes,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Le bas laisse la place à la barre de navigation flottante.
          padding: EdgeInsets.fromLTRB(20, 24, 20, bas + 24),
          children: [
            _barreTitre(),
            const SizedBox(height: 24),
            // Parcours prêt : la liste devient un simple récapitulatif.
            if (!pret) ...[
              _ligneRecherche(commandes.length),
              const SizedBox(height: 14),
              _filtres(),
              const SizedBox(height: 16),
            ],
            ..._contenu(commandes),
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
          onPressed: _grossesSeulement || _recherche.isNotEmpty
              ? _reinitialiserFiltres
              : null,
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
          tooltip: 'Actualiser',
          onPressed: _chargement ? null : _chargerCommandes,
          icon: const Icon(LucideIcons.arrowUpRight, size: 26),
          color: Habibo.texte,
          disabledColor: Habibo.texte,
        ),
      ],
    );
  }

  void _reinitialiserFiltres() {
    _rechercheController.clear();
    setState(() {
      _recherche = '';
      _grossesSeulement = false;
    });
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
                hintText: 'Rechercher une commande',
                hintStyle: const TextStyle(
                  color: Habibo.texteDiscret,
                  fontSize: 13,
                ),
                prefixIcon: const Icon(
                  LucideIcons.search,
                  size: 16,
                  color: Habibo.texteDiscret,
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
          '$nombre commande${nombre > 1 ? 's' : ''}',
          style: const TextStyle(color: Habibo.texte, fontSize: 12),
        ),
      ],
    );
  }

  Widget _filtres() {
    return Row(
      children: [
        PastilleFiltre(
          libelle: 'Tous',
          actif: !_grossesSeulement,
          onTap: () => setState(() => _grossesSeulement = false),
        ),
        const SizedBox(width: 8),
        PastilleFiltre(
          libelle: 'Grosses commandes',
          actif: _grossesSeulement,
          onTap: () => setState(() => _grossesSeulement = true),
        ),
      ],
    );
  }

  List<Widget> _contenu(List<Commande> commandes) {
    if (_chargement && _commandes.isEmpty) {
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
            onPressed: _chargerCommandes,
            style: TextButton.styleFrom(foregroundColor: Habibo.bleu),
            child: const Text('Réessayer'),
          ),
        ),
      ];
    }

    if (commandes.isEmpty) {
      return [
        _message(
          _commandes.isEmpty
              ? 'Ce journal ne contient encore aucune commande.'
              : 'Aucun résultat.',
        ),
      ];
    }

    return [
      for (var i = 0; i < commandes.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        _carteCommande(commandes[i]),
      ],
    ];
  }

  /// Une commande, comme une carte de journal : l'article en haut, la
  /// quantité et « GROSSE » en bas. Toucher la carte montre les emplacements.
  Widget _carteCommande(Commande commande) {
    final grosse = _estGrosse(commande);
    final enChargement = _commandeEnChargement == commande.idCommande;
    final packs = commande.quantiteDemande;

    return Material(
      color: Habibo.surface,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _commandeEnChargement != null
            ? null
            : () => _consulterEmplacements(commande),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      commande.nomArticle.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Habibo.texte,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (enChargement)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Habibo.bleu,
                      ),
                    )
                  else
                    const Icon(
                      LucideIcons.mapPin,
                      size: 16,
                      color: Habibo.texteDiscret,
                      semanticLabel: 'Voir les emplacements',
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    '$packs PACK${packs > 1 ? 'S' : ''}',
                    style: const TextStyle(
                      color: Habibo.texte,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  if (grosse)
                    const Text(
                      'GROSSE',
                      style: TextStyle(
                        color: Habibo.vert,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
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

  /// Feuille qui monte du bas : les emplacements proposés pour une commande.
  Widget _feuilleEmplacements(
    BuildContext contexteFeuille,
    Commande commande,
    List<MeilleurEmplacement> emplacements,
  ) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(contexteFeuille).size.height * 0.8,
      ),
      decoration: const BoxDecoration(
        color: Habibo.fond,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: Habibo.bordure,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const Text(
                'Meilleurs emplacements',
                style: TextStyle(
                  color: Habibo.texte,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${commande.nomArticle} · ${commande.quantiteDemande} '
                'pack${commande.quantiteDemande > 1 ? 's' : ''} à prélever',
                style: const TextStyle(
                  color: Habibo.texteSecondaire,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 16),
              if (emplacements.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Aucun emplacement disponible pour cet article.',
                    style: TextStyle(color: Habibo.texteSecondaire),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: emplacements.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final emplacement = emplacements[index];
                      return _ligneEmplacement(
                        emplacement,
                        onTap: () {
                          Navigator.of(contexteFeuille).pop();
                          _ouvrirInsertion(commande, emplacement);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ligneEmplacement(
    MeilleurEmplacement emplacement, {
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: Habibo.carte(rayon: 18),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Habibo.bleuDoux,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    LucideIcons.mapPin,
                    size: 20,
                    color: Habibo.bleu,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        emplacement.nomEmplacement,
                        style: const TextStyle(
                          color: Habibo.texte,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        emplacement.nomRack,
                        style: const TextStyle(
                          color: Habibo.texteSecondaire,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                _pastille(
                  '${emplacement.quantiteAPrelever} packs',
                  Habibo.vert,
                  Habibo.vertDoux,
                ),
                const SizedBox(width: 6),
                const Icon(
                  LucideIcons.chevronRight,
                  size: 20,
                  color: Habibo.texteDiscret,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pastille(String texte, Color couleur, Color fond) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        style: TextStyle(
          color: couleur,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

enum _EtatParcours { aGenerer, generation, pret }
