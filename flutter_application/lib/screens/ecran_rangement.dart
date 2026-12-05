import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application/models/ligne_rangement.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/bouton_profil.dart';
import 'package:flutter_application/widgets/bouton_retour.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/pastille_filtre.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Rangement d'une entrée affectée : pour chaque ligne, l'opérateur pose
/// l'article sur l'emplacement indiqué, puis confirme « C'est posé ».
class EcranRangement extends StatefulWidget {
  const EcranRangement({
    super.key,
    required this.journalId,
    required this.referenceJournal,
    required this.baseUrl,
    required this.accessToken,
  });

  final int journalId;
  final String referenceJournal;
  final String baseUrl;
  final String accessToken;

  @override
  State<EcranRangement> createState() => _EcranRangementState();
}

class _EcranRangementState extends State<EcranRangement> {
  List<LigneRangement> _lignes = [];
  String? _erreur;
  bool _chargement = true;

  /// 0 : à poser, 1 : posés.
  int _filtre = 0;

  /// Ligne en cours de confirmation (son bouton affiche un chargement).
  int? _ligneEnCours;

  Map<String, String> get _entetes => {
    'accept': 'application/json',
    'Authorization': 'Bearer ${widget.accessToken}',
  };

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });

    try {
      final uri = Uri.parse(
        '${widget.baseUrl}/journaux-mouvements/${widget.journalId}/rangement',
      );
      final response = await http.get(uri, headers: _entetes);

      if (response.statusCode != 200) {
        throw Exception(
          'Impossible de charger le rangement (${response.statusCode})',
        );
      }

      final donnees = jsonDecode(utf8.decode(response.bodyBytes));
      if (donnees is! Map<String, dynamic> || donnees['lignes'] is! List) {
        throw const FormatException('Réponse inattendue du serveur');
      }

      final lignes = (donnees['lignes'] as List)
          .map((e) => LigneRangement.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;
      setState(() => _lignes = lignes);
    } catch (erreur) {
      if (!mounted) return;
      setState(() {
        _erreur = erreur.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  Future<void> _poser(LigneRangement ligne) async {
    setState(() => _ligneEnCours = ligne.mouvementId);

    try {
      final uri = Uri.parse(
        '${widget.baseUrl}/rangements/${ligne.mouvementId}/poser',
      );
      final response = await http.post(uri, headers: _entetes);

      if (response.statusCode != 200) {
        throw Exception(_messageErreur(response) ?? 'Confirmation impossible');
      }

      final posee = LigneRangement.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
      if (!mounted) return;

      setState(() {
        _lignes = [
          for (final l in _lignes)
            l.mouvementId == posee.mouvementId ? posee : l,
        ];
      });

      final reste = _aPoser.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reste == 0
                ? 'Tout est rangé.'
                : '${posee.nomArticle} posé sur ${posee.nomEmplacement}.',
          ),
        ),
      );
    } catch (erreur) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(erreur.toString().replaceFirst('Exception: ', '')),
        ),
      );
      // Un autre opérateur a peut-être posé la ligne entre-temps.
      _charger();
    } finally {
      if (mounted) setState(() => _ligneEnCours = null);
    }
  }

  static String? _messageErreur(http.Response response) {
    try {
      final corps = jsonDecode(utf8.decode(response.bodyBytes));
      if (corps is Map && corps['message'] is String) {
        return corps['message'] as String;
      }
    } catch (_) {}
    return null;
  }

  List<LigneRangement> get _aPoser =>
      _lignes.where((l) => !l.estPosee).toList();

  List<LigneRangement> get _posees => _lignes.where((l) => l.estPosee).toList();

  static String _jour(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  static String _heure(DateTime date) =>
      '${date.hour.toString().padLeft(2, '0')}:'
      '${date.minute.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------------
  // Affichage : même hiérarchie que la liste des journaux
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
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
                  builder: (contexteCorps) =>
                      _panneau(MediaQuery.paddingOf(contexteCorps).bottom),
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
            'RANGEMENT',
            style: TextStyle(
              color: Habibo.texte,
              fontSize: 22,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.referenceJournal} · posez chaque produit sur son '
            'emplacement, puis confirmez.',
            style: const TextStyle(color: Habibo.texte, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// Grand panneau bleu pâle aux angles du haut arrondis, qui contient la liste.
  Widget _panneau(double bas) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      clipBehavior: Clip.antiAlias,
      child: RefreshIndicator(
        color: Habibo.bleu,
        onRefresh: _charger,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          // Le bas laisse la place à la barre de navigation flottante.
          padding: EdgeInsets.fromLTRB(20, 24, 20, bas + 24),
          children: [
            _barreTitre(),
            const SizedBox(height: 24),
            _avancement(),
            const SizedBox(height: 14),
            _filtres(),
            const SizedBox(height: 16),
            ..._contenu(),
          ],
        ),
      ),
    );
  }

  Widget _barreTitre() {
    return Row(
      children: [
        const SizedBox(
          width: 48,
          height: 48,
          child: Icon(LucideIcons.packageOpen, size: 26, color: Habibo.texte),
        ),
        Expanded(
          child: Text(
            _filtre == 0 ? 'À POSER' : 'POSÉS',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Habibo.texte,
              fontSize: 18,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Actualiser',
          onPressed: _chargement ? null : _charger,
          icon: const Icon(LucideIcons.rotateCw, size: 24),
          color: Habibo.texte,
          disabledColor: Habibo.texteDiscret,
        ),
      ],
    );
  }

  /// Barre d'avancement, à la place de la recherche de la liste des journaux.
  Widget _avancement() {
    final total = _lignes.length;
    final posees = _posees.length;
    final fini = total > 0 && posees == total;

    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : posees / total,
              minHeight: 8,
              backgroundColor: const Color(0xFFD9E5F2),
              color: fini ? Habibo.vert : Habibo.bleu,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$posees / $total posé${posees > 1 ? 's' : ''}',
          style: const TextStyle(color: Habibo.texte, fontSize: 12),
        ),
      ],
    );
  }

  Widget _filtres() {
    return Row(
      children: [
        PastilleFiltre(
          libelle: 'À poser · ${_aPoser.length}',
          actif: _filtre == 0,
          onTap: () => setState(() => _filtre = 0),
        ),
        const SizedBox(width: 8),
        PastilleFiltre(
          libelle: 'Posés · ${_posees.length}',
          actif: _filtre == 1,
          onTap: () => setState(() => _filtre = 1),
        ),
      ],
    );
  }

  List<Widget> _contenu() {
    if (_chargement && _lignes.isEmpty) {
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
            onPressed: _charger,
            style: TextButton.styleFrom(foregroundColor: Habibo.bleu),
            child: const Text('Réessayer'),
          ),
        ),
      ];
    }

    if (_lignes.isEmpty) {
      return [
        _message('Rien à ranger : cette entrée est entièrement en réserve.'),
      ];
    }

    final lignes = _filtre == 0 ? _aPoser : _posees;
    if (lignes.isEmpty) {
      return [
        _filtre == 0
            ? _message('Tout est rangé.', couleur: Habibo.vert)
            : _message('Aucun produit posé pour le moment.'),
      ];
    }

    return [
      for (var i = 0; i < lignes.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        _carteLigne(lignes[i]),
      ],
    ];
  }

  /// Une consigne, comme une carte de journal : l'emplacement et la quantité
  /// en haut, l'article au milieu, l'action ou l'état en bas.
  Widget _carteLigne(LigneRangement ligne) {
    final enCours = _ligneEnCours == ligne.mouvementId;
    final posee = ligne.estPosee;
    final unite = ligne.nomConditionnement?.toLowerCase() ?? 'colis';

    return Material(
      color: Habibo.surface,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${ligne.nomRack} · ${ligne.nomEmplacement}',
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
                Text(
                  '${ligne.nombreConditionnements} $unite',
                  style: const TextStyle(color: Habibo.texte, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              ligne.nomArticle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Habibo.texte, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              [
                'Étage ${ligne.numeroEtage}',
                '${ligne.quantitePieces} pièce${ligne.quantitePieces > 1 ? 's' : ''}',
                if (ligne.dlc != null) 'DLC ${_jour(ligne.dlc!)}',
              ].join(' · '),
              style: const TextStyle(
                color: Habibo.texteSecondaire,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  posee ? LucideIcons.circleCheck : LucideIcons.arrowDownLeft,
                  size: 18,
                  color: Habibo.vert,
                ),
                const Spacer(),
                if (posee)
                  Text(
                    'POSÉ À ${_heure(ligne.dateRangement!)}',
                    style: const TextStyle(
                      color: Habibo.vert,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  SizedBox(
                    height: 36,
                    child: FilledButton(
                      onPressed: _ligneEnCours != null
                          ? null
                          : () => _poser(ligne),
                      style: FilledButton.styleFrom(
                        backgroundColor: Habibo.bleu,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Habibo.bleuDoux,
                        disabledForegroundColor: Habibo.bleu,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: enCours
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Habibo.bleu,
                              ),
                            )
                          : const Text(
                              'C’EST POSÉ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          ],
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
}
