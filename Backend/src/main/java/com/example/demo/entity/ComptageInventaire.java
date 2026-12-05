package com.example.demo.entity;

import java.time.LocalDate;
import java.time.LocalDateTime;

import jakarta.persistence.*;

@Entity
// Un comptage par lot (article + DLC + DLV) et par emplacement : un meme lot
// range dans deux emplacements donne deux comptages. Les comptages anciens,
// sans dates, gardent dlc et dlv vides.
@Table(name = "t_comptage_inventaire", uniqueConstraints = @UniqueConstraint(
        name = "uq_comptage_lot_emplacement",
        columnNames = { "detail_journal_id", "emplacement_id", "dlc", "dlv" }))
public class ComptageInventaire {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @ManyToOne(optional = false)
    @JoinColumn(name = "detail_journal_id", nullable = false)
    private DetailJournal detailJournal;

    @ManyToOne(optional = false)
    @JoinColumn(name = "emplacement_id", nullable = false)
    private Emplacement emplacement;

    @ManyToOne 
    @JoinColumn(name = "user_id")
    User user;

    // Stock que le logiciel croyait avoir au premier comptage de cet emplacement.
    // Fige une seule fois (INSERT de ComptageInventaireRepository.ajouterOuIncrementer) ;
    // vide pour les comptages anciens. L'ecart se deduit : quantiteComptee - quantiteTheorique.
    @Column(name = "quantite_theorique")
    private Integer quantiteTheorique;

    public Integer getQuantiteTheorique() {
        return quantiteTheorique;
    }

    public User getUser() {
        return user;
    }

    public void setUser(User user) {
        this.user = user;
    }

    @Column(name = "dlc")
    private LocalDate dlc;

    @Column(name = "dlv")
    private LocalDate dlv;

    public LocalDate getDlc() {
        return dlc;
    }

    public LocalDate getDlv() {
        return dlv;
    }

    @Column(name = "quantite_comptee", nullable = false)
    private Integer quantiteComptee;

    @Column(name = "date_comptage", nullable = false)
    private LocalDateTime dateComptage;

    public ComptageInventaire() {
    }

    public Long getId() {
        return id;
    }

    public DetailJournal getDetailJournal() {
        return detailJournal;
    }

    public Emplacement getEmplacement() {
        return emplacement;
    }

    public Integer getQuantiteComptee() {
        return quantiteComptee;
    }

    public LocalDateTime getDateComptage() {
        return dateComptage;
    }
}
