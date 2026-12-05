package com.example.demo.projection;

import java.time.LocalDate;

/** Un lot (article + DLC + DLV) present dans un emplacement, avec sa quantite en pieces. */
public interface LotEmplacementProjection {

    Long getArticleId();

    String getNomArticle();

    LocalDate getDlc();

    LocalDate getDlv();

    Integer getQuantite();
}
