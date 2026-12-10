# La configuration publique du terraform.
#
# **Ce fichier est suivi par git, et le depot est PUBLIC.** Rien de secret
# n'y entre : les secrets vivent dans `secrets.auto.tfvars`, que terraform
# charge tout seul et que `.gitignore` tient hors de vue.
#
# Scinde le 10 decembre 2026, apres qu'une reprise des secrets de la Lambda
# eut ecrit dix-neuf cles ici — dans un fichier qu'un `git add -A` aurait
# publie.
#
#   Un fichier qui porte parfois un secret est un fichier qui le portera le
#   jour ou personne ne regarde.

domaine = "ontbible.com"
api_domaine = "api.ontbible.com"
