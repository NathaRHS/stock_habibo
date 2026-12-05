import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_application/theme/habibo.dart';
import 'package:flutter_application/widgets/bouton_profil.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Éléments communs aux écrans de scan (réception, comptage, prélèvement) :
/// même en-tête blanc, même panneau bleu « FORMULAIRE », mêmes champs.

String formaterJourScan(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';

/// « HABIBO GROUP » et profil, flèche retour, titre, sous-titre, puis un bloc
/// facultatif (l'emplacement concerné). [action] se place à droite du retour.
class EnteteFormulaireScan extends StatelessWidget {
  const EnteteFormulaireScan({
    super.key,
    required this.titre,
    required this.sousTitre,
    this.bloc,
    this.action,
  });

  final String titre;
  final String sousTitre;
  final Widget? bloc;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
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
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: 'Retour',
                onPressed: () => Navigator.of(context).maybePop(),
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
                icon: const Icon(
                  LucideIcons.arrowLeft,
                  size: 28,
                  color: Habibo.bleu,
                ),
              ),
              const Spacer(),
              ?action,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            titre,
            style: const TextStyle(
              color: Habibo.texte,
              fontSize: 22,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sousTitre,
            style: const TextStyle(color: Habibo.texte, fontSize: 13),
          ),
          if (bloc != null) ...[const SizedBox(height: 20), bloc!],
        ],
      ),
    );
  }
}

/// Le rack dessiné, un trait, puis l'emplacement en grand et ses détails.
class BlocEmplacementScan extends StatelessWidget {
  const BlocEmplacementScan({
    super.key,
    required this.nomEmplacement,
    required this.article,
    required this.lignes,
  });

  final String nomEmplacement;

  /// En italique sous l'emplacement.
  final String article;

  /// Détails, une ligne chacun (rack et niveau, quantité attendue…).
  final List<String> lignes;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset(
          'assets/images/rack_habibo.png',
          height: 84,
          cacheHeight: 300,
          fit: BoxFit.contain,
        ),
        const SizedBox(width: 12),
        Container(width: 1.5, height: 70, color: Habibo.texte),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nomEmplacement,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Habibo.texte,
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                article,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Habibo.texte,
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),
              for (var i = 0; i < lignes.length; i++) ...[
                SizedBox(height: i == 0 ? 4 : 2),
                Text(
                  lignes[i],
                  style: TextStyle(
                    color: i == 0 ? Habibo.texte : Habibo.texteSecondaire,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Grand panneau bleu pâle « FORMULAIRE », qui descend jusqu'en bas de l'écran.
class PanneauFormulaireScan extends StatelessWidget {
  const PanneauFormulaireScan({
    super.key,
    required this.bas,
    required this.children,
    this.titre = 'FORMULAIRE',
  });

  /// Place laissée sous le contenu pour la barre de navigation flottante.
  final double bas;
  final String titre;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 24, left: 12, right: 12),
      padding: EdgeInsets.fromLTRB(20, 28, 20, bas + 24),
      decoration: const BoxDecoration(
        color: Habibo.bleuDoux,
        borderRadius: BorderRadius.vertical(top: Radius.circular(44)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            titre,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Habibo.texte,
              fontSize: 18,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 28),
          ...children,
        ],
      ),
    );
  }
}

class EtiquetteScan extends StatelessWidget {
  const EtiquetteScan(this.texte, {super.key});

  final String texte;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        texte.toUpperCase(),
        style: const TextStyle(
          color: Habibo.texte,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class TexteErreurScan extends StatelessWidget {
  const TexteErreurScan(this.erreur, {super.key});

  final String? erreur;

  @override
  Widget build(BuildContext context) {
    if (erreur == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        erreur!,
        style: const TextStyle(color: Habibo.rouge, fontSize: 13),
      ),
    );
  }
}

/// Champ blanc aux angles peu arrondis, avec un liseré rouge en cas d'erreur.
InputDecoration decorationChampScan({
  String? hint,
  bool erreur = false,
  Widget? suffixIcon,
}) {
  OutlineInputBorder bordure(Color couleur) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: couleur),
  );

  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Habibo.texteDiscret, fontSize: 13),
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    suffixIcon: suffixIcon,
    enabledBorder: bordure(erreur ? Habibo.rouge : Colors.transparent),
    disabledBorder: bordure(Colors.transparent),
    focusedBorder: bordure(erreur ? Habibo.rouge : Habibo.bleu),
  );
}

/// Code-barres : saisie libre, ou la caméra avec l'icône à droite.
class ChampCodeScan extends StatelessWidget {
  const ChampCodeScan({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onScanner,
    this.erreur = false,
    this.onChanged,
    this.onSubmitted,
    this.hint = 'Scannez d’abord l’article',
  });

  final TextEditingController controller;
  final bool enabled;
  final bool erreur;
  final VoidCallback onScanner;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      textInputAction: TextInputAction.next,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: const TextStyle(color: Habibo.texte, fontSize: 15),
      decoration: decorationChampScan(
        hint: hint,
        erreur: erreur,
        suffixIcon: IconButton(
          tooltip: 'Ouvrir la caméra',
          onPressed: enabled ? onScanner : null,
          icon: const Icon(LucideIcons.scanLine, size: 22, color: Habibo.bleu),
        ),
      ),
    );
  }
}

/// Une date du lot (DLV ou DLC). Sans [onTap], elle est imposée : on la lit
/// seulement, avec un cadenas à la place du calendrier.
class ChampDateScan extends StatelessWidget {
  const ChampDateScan({
    super.key,
    required this.libelle,
    required this.date,
    this.onTap,
    this.erreur = false,
  });

  final String libelle;
  final DateTime? date;
  final VoidCallback? onTap;
  final bool erreur;

  @override
  Widget build(BuildContext context) {
    final lectureSeule = onTap == null;

    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: erreur ? Habibo.rouge : Colors.transparent),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      libelle,
                      style: const TextStyle(
                        color: Habibo.texteSecondaire,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      date == null ? 'JJ/MM/AAAA' : formaterJourScan(date!),
                      style: TextStyle(
                        color: date == null
                            ? Habibo.texteDiscret
                            : Habibo.texte,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                lectureSeule ? LucideIcons.lock : LucideIcons.calendar,
                size: 18,
                color: lectureSeule ? Habibo.texteDiscret : Habibo.bleu,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// DLV puis DLC, côte à côte.
class ChampsLotScan extends StatelessWidget {
  const ChampsLotScan({
    super.key,
    required this.dlv,
    required this.dlc,
    this.onDlv,
    this.onDlc,
    this.erreur = false,
  });

  final DateTime? dlv;
  final DateTime? dlc;
  final VoidCallback? onDlv;
  final VoidCallback? onDlc;
  final bool erreur;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ChampDateScan(
            libelle: 'DLV',
            date: dlv,
            onTap: onDlv,
            erreur: erreur,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ChampDateScan(
            libelle: 'DLC',
            date: dlc,
            onTap: onDlc,
            erreur: erreur,
          ),
        ),
      ],
    );
  }
}

/// Une flèche de chaque côté du nombre : à gauche on diminue, à droite on augmente.
class ChampQuantiteScan extends StatelessWidget {
  const ChampQuantiteScan({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onChanged,
    this.focusNode,
    this.erreur = false,
    this.onSubmitted,
    this.minimum = 1,
    this.maximum,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool enabled;
  final bool erreur;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;
  final int minimum;
  final int? maximum;

  void _changer(int ecart) {
    final actuelle = int.tryParse(controller.text.trim()) ?? 0;
    var nouvelle = actuelle + ecart;
    if (nouvelle < minimum) nouvelle = minimum;
    if (maximum != null && nouvelle > maximum!) nouvelle = maximum!;
    controller.text = '$nouvelle';
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final quantite = int.tryParse(controller.text.trim()) ?? 0;
    final peutAugmenter = maximum == null || quantite < maximum!;

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: erreur ? Habibo.rouge : Colors.transparent),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Diminuer',
            onPressed: quantite > minimum && enabled
                ? () => _changer(-1)
                : null,
            icon: const Icon(LucideIcons.moveLeft, size: 30),
            color: Habibo.texte,
            disabledColor: Habibo.texteDiscret,
          ),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              textInputAction: TextInputAction.done,
              onChanged: (_) => onChanged(),
              onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
              style: const TextStyle(
                color: Habibo.texte,
                fontSize: 30,
                fontWeight: FontWeight.w700,
              ),
              decoration: const InputDecoration(
                hintText: '0',
                hintStyle: TextStyle(color: Habibo.texteDiscret),
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Augmenter',
            onPressed: enabled && peutAugmenter ? () => _changer(1) : null,
            icon: const Icon(LucideIcons.moveRight, size: 30),
            color: Habibo.texte,
            disabledColor: Habibo.texteDiscret,
          ),
        ],
      ),
    );
  }
}

/// Le bouton bleu centré qui enregistre le formulaire.
class BoutonValiderScan extends StatelessWidget {
  const BoutonValiderScan({
    super.key,
    required this.enCours,
    required this.onPressed,
    this.libelle = 'Valider',
  });

  final bool enCours;
  final VoidCallback? onPressed;
  final String libelle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 170,
        height: 46,
        child: FilledButton(
          onPressed: enCours ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Habibo.bleu,
            foregroundColor: Colors.white,
            disabledBackgroundColor: Habibo.bleu.withValues(alpha: 0.6),
            disabledForegroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: enCours
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  libelle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Bandeau de message (erreur en rouge, succès en vert).
class MessageScan extends StatelessWidget {
  const MessageScan(
    this.texte, {
    super.key,
    required this.icone,
    required this.couleur,
    required this.fond,
  });

  final String texte;
  final IconData icone;
  final Color couleur;
  final Color fond;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icone, color: couleur, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              texte,
              style: TextStyle(
                color: couleur,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Squelette commun : en-tête blanc, puis le panneau qui remplit l'écran,
/// et la barre de navigation flottante.
class PageFormulaireScan extends StatelessWidget {
  const PageFormulaireScan({
    super.key,
    required this.entete,
    required this.panneau,
    required this.barreNavigation,
  });

  final Widget entete;
  final Widget Function(double bas) panneau;
  final Widget barreNavigation;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        // Le formulaire passe sous la barre de navigation flottante.
        extendBody: true,
        bottomNavigationBar: barreNavigation,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: entete),
                  // Le panneau bleu remplit le reste de l'écran, jusqu'en bas.
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Builder(
                      builder: (contexteCorps) =>
                          panneau(MediaQuery.paddingOf(contexteCorps).bottom),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
