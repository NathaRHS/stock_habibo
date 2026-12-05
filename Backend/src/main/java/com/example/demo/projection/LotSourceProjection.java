package com.example.demo.projection;

/** Une ligne de journal d'entree (le lot d'origine) et son stock dans un emplacement. */
public interface LotSourceProjection {

    Long getDetailJournalId();

    Integer getQuantite();
}
