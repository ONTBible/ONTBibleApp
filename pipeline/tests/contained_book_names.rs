//! Un nom de livre contenu dans un autre ne doit jamais l'emporter sur lui.
//!
//! Les écritures sans capitale — hébreu, japonais, chinois — se lisent sans
//! frontière de mot : une préposition collée précède le nom hébreu sans
//! espace, et le chinois n'en écrit aucune. Le risque est donc précis :
//! הושע (Osée) est contenu dans יהושע (Josué), et « יהושע 1:1 » ne doit
//! jamais rendre Osée. Demande de la session iOS, le 24 décembre 2026.
//!
//! ## Pourquoi un fichier à part
//!
//! Le balayeur lit sa liste de livres dans un registre posé une fois par
//! processus, et les épreuves du module y posent une liste de quatre noms. Ici
//! il faut la table entière, et le vrai balayeur plutôt qu'une imitation :
//! un fichier de `tests/` tourne dans son propre processus.
#![cfg(feature = "parsers")]

use std::collections::BTreeMap;

use ont::inline::{declarer_les_livres, parse_inline, Systeme};
use ont::schema::Inline;
use ont::usfm::{ReceivedBook, RECEIVED_BOOKS};

fn declare_the_whole_table() {
    let books: BTreeMap<String, Systeme> = RECEIVED_BOOKS
        .iter()
        .flat_map(|b| b.names())
        .map(|n| (n.to_string(), Systeme::Recu))
        .collect();
    declarer_les_livres(books);
}

fn books_read_in(source: &str) -> Vec<String> {
    parse_inline(source)
        .into_iter()
        .filter_map(|node| match node {
            Inline::Reference { livre, .. } => Some(livre),
            _ => None,
        })
        .collect()
}

/// Les paires « court contenu dans long » d'une colonne, entre deux livres
/// différents.
fn contained_pairs(
    column: fn(&ReceivedBook) -> &'static [&'static str],
) -> Vec<(&'static str, &'static str)> {
    let names: Vec<(&str, &str)> = RECEIVED_BOOKS
        .iter()
        .flat_map(|b| column(b).iter().map(move |n| (*n, b.usfm)))
        .collect();
    let mut pairs = Vec::new();
    for (short, short_book) in &names {
        for (long, long_book) in &names {
            if short != long && short_book != long_book && long.contains(short) {
                pairs.push((*short, *long));
            }
        }
    }
    pairs
}

fn uncased_pairs() -> Vec<(&'static str, &'static str)> {
    let mut pairs = contained_pairs(|b| b.he);
    pairs.extend(contained_pairs(|b| b.ja));
    pairs.extend(contained_pairs(|b| b.zh_hans));
    pairs
}

#[test]
fn joshua_is_never_read_as_hosea() {
    declare_the_whole_table();
    assert_eq!(books_read_in("יהושע 1:1"), ["יהושע"]);
    // La préposition collée : « dans Josué ».
    assert_eq!(books_read_in("ביהושע 1:1"), ["יהושע"]);
    assert_eq!(books_read_in("*יהושע* 1:1"), ["יהושע"]);
    // Et Osée reste lisible seul.
    assert_eq!(books_read_in("הושע 1:1"), ["הושע"]);
}

#[test]
fn the_longer_name_wins_for_every_contained_pair() {
    declare_the_whole_table();
    for (short, long) in uncased_pairs() {
        for source in [
            format!("{long} 3:4"),
            format!("*{long}* 3:4"),
            // Collé à ce qui précède, comme une préposition hébraïque.
            format!("ב{long} 3:4"),
        ] {
            assert_eq!(
                books_read_in(&source),
                [long],
                "« {source} » : {short} est contenu dans {long}"
            );
        }
    }
}

/// La liste est écrite, pour qu'une paire neuve se voie : ajouter un nom à la
/// table qui en contient un autre fait rougir ici, et oblige à la regarder.
#[test]
fn the_contained_pairs_are_the_known_ones() {
    assert_eq!(
        uncased_pairs(),
        [
            ("הושע", "יהושע"),
            ("יוחנן", "אגרת יוחנן א׳"),
            ("יוחנן", "אגרת יוחנן ב׳"),
            ("יוחנן", "אגרת יוחנן ג׳"),
            ("יוחנן", "חזון יוחנן"),
        ]
    );
}
