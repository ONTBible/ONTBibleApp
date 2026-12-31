#!/usr/bin/env swift
// Refuse une capture qui montre un écran à ne pas publier.
//
// La garde de contraste voit qu'un écran est rendu, pas ce qu'il dit : la
// vitrine a montré une fiche « Terme non documenté » sans rougir, et une
// alerte système passerait de même. Ici on lit le texte de l'image.

import Foundation
import Vision

let refused = ["non documenté", "Would Like to Send", "souhaite vous envoyer"]

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage : check-capture-text.swift <image>\n".utf8))
    exit(2)
}

let path = CommandLine.arguments[1]
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.recognitionLanguages = ["fr-FR", "en-US"]

do {
    try VNImageRequestHandler(url: URL(fileURLWithPath: path)).perform([request])
} catch {
    print("  \(path)  ✗ illisible : \(error.localizedDescription)")
    exit(1)
}

let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
// Une image dont on ne lit rien ne prouve rien : la garde ne doit pas passer à vide.
guard !lines.isEmpty else {
    print("  \(path)  ✗ aucun texte lu")
    exit(1)
}

let text = lines.joined(separator: " ")
if let found = refused.first(where: { text.localizedCaseInsensitiveContains($0) }) {
    print("  \(path)  ✗ écran à refuser : « \(found) »")
    exit(1)
}
