import 'package:flutter/material.dart';
import 'package:flutter_application/screens/ecran_scanner_code_barres.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/barre_navigation.dart';
import 'package:flutter_application/widgets/formulaire_scan.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class EcranInsertionSortie extends StatefulWidget {
  const EcranInsertionSortie({
    super.key,
    required this.baseUrl,
    required this.idEmplacement,
    required this.idCommande,
    required this.journalId,
    required this.articleId,
    required this.nomArticle,
    required this.nomRack,
    required this.nomEmplacement,
    required this.quantiteMaximale,
    required this.dlc,
  });

  final String baseUrl;
  final int idEmplacement;
  final int idCommande;
  final int journalId;
  final int articleId;
  final String nomArticle;
  final String nomRack;
  final String nomEmplacement;
  final int quantiteMaximale;
  final DateTime dlc;

  @override
  State<EcranInsertionSortie> createState() => _EcranInsertionSortieState();
}

/// Prélèvement depuis un emplacement choisi, dans le même formulaire que le
/// comptage. Cet écran vérifie la saisie ; l'enregistrement se fait dans le
/// parcours de picking.
class _EcranInsertionSortieState extends State<EcranInsertionSortie> {
  final _codeBarresController = TextEditingController();
  final _quantiteController = TextEditingController(text: '1');
  final _quantiteFocusNode = FocusNode();

  String? _erreurCode;
  String? _erreurQuantite;
  String? _succes;

  @override
  void dispose() {
    _codeBarresController.dispose();
    _quantiteController.dispose();
    _quantiteFocusNode.dispose();
    super.dispose();
  }

  Future<void> _ouvrirScanner() async {
    final codeBarres = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const EcranScannerCodeBarres()),
    );

    if (!mounted || codeBarres == null) return;

    setState(() {
      _codeBarresController.text = codeBarres;
      _erreurCode = null;
    });
    _quantiteFocusNode.requestFocus();
  }

  void _verifierPrelevement() {
    final quantite = int.tryParse(_quantiteController.text.trim());
    final maximum = widget.quantiteMaximale;

    setState(() {
      _succes = null;
      _erreurCode = _codeBarresController.text.trim().isEmpty
          ? 'Le code-barres est obligatoire.'
          : null;
      _erreurQuantite = quantite == null || quantite <= 0
          ? 'Saisissez une quantité strictement positive.'
          : quantite > maximum
          ? 'Au maximum $maximum conditionnements depuis cet emplacement.'
          : null;
      if (_erreurCode == null && _erreurQuantite == null) {
        _succes =
            '$quantite conditionnement(s) prêts à être prélevés '
            'depuis ${widget.nomEmplacement}.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final maximum = widget.quantiteMaximale;

    return PageFormulaireScan(
      barreNavigation: BarreNavigation(
        actif: OngletNavigation.commandes,
        onSelection: (_) {},
      ),
      entete: EnteteFormulaireScan(
        titre: 'PRÉLÈVEMENT',
        sousTitre: 'Commande n° ${widget.idCommande}',
        bloc: BlocEmplacementScan(
          nomEmplacement: widget.nomEmplacement,
          article: widget.nomArticle,
          lignes: [
            widget.nomRack,
            'Disponible : $maximum pack${maximum > 1 ? 's' : ''}',
          ],
        ),
      ),
      panneau: (bas) => PanneauFormulaireScan(
        bas: bas,
        children: [
          const EtiquetteScan('Scannez ou saisissez le code'),
          ChampCodeScan(
            controller: _codeBarresController,
            enabled: true,
            erreur: _erreurCode != null,
            onScanner: _ouvrirScanner,
            onChanged: (_) {
              if (_erreurCode != null) setState(() => _erreurCode = null);
            },
            onSubmitted: (_) => _quantiteFocusNode.requestFocus(),
          ),
          TexteErreurScan(_erreurCode),
          const SizedBox(height: 22),
          // Le lot de l'emplacement proposé : on le lit seulement.
          const EtiquetteScan('Lot à prélever'),
          ChampDateScan(libelle: 'DLC', date: widget.dlc),
          const SizedBox(height: 22),
          const EtiquetteScan('Quantité (packs)'),
          ChampQuantiteScan(
            controller: _quantiteController,
            focusNode: _quantiteFocusNode,
            enabled: true,
            erreur: _erreurQuantite != null,
            maximum: maximum,
            onChanged: () => setState(() => _erreurQuantite = null),
            onSubmitted: _verifierPrelevement,
          ),
          TexteErreurScan(_erreurQuantite),
          if (_succes != null) ...[
            const SizedBox(height: 16),
            MessageScan(
              _succes!,
              icone: LucideIcons.circleCheck,
              couleur: Habibo.vert,
              fond: Habibo.vertDoux,
            ),
          ],
          const SizedBox(height: 28),
          BoutonValiderScan(
            enCours: false,
            onPressed: _verifierPrelevement,
            libelle: 'Vérifier',
          ),
        ],
      ),
    );
  }
}
