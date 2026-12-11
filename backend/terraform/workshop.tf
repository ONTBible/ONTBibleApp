# Les deux canaux de l'atelier, rangés dans S3 (#605).
#
# Avant, les deux paquets vivaient dans le zip de la Lambda : mettre un canal à
# jour demandait de la redéployer. Ici, un canal se met à jour en déposant un
# objet, et la Lambda le relit dans la minute (`infrastructure/workshop_s3.rs`).
#
#     lambda-atelier/atelier.json.gz          le canal publié — les testeurs
#     lambda-atelier-essai/atelier.json.gz    le canal essai — l'auteur
#
# Le préfixe est le nom de la branche du dépôt privé dont le paquet est tiré.
#
# ## Ce bucket porte des textes privés
#
# D'où chaque ligne ci-dessous : aucun accès public possible, même par erreur
# d'ACL ; chiffrement au repos ; TLS exigé ; et la Lambda ne lit que les deux
# préfixes. Les versions sont gardées 90 jours, pour revenir en arrière si un
# paquet publié se révèle faux.

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "workshop" {
  bucket = "ont-atelier-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket_public_access_block" "workshop" {
  bucket                  = aws_s3_bucket.workshop.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "workshop" {
  bucket = aws_s3_bucket.workshop.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "workshop" {
  bucket = aws_s3_bucket.workshop.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "workshop" {
  bucket = aws_s3_bucket.workshop.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "workshop" {
  bucket = aws_s3_bucket.workshop.id

  rule {
    id     = "anciennes-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }

  depends_on = [aws_s3_bucket_versioning.workshop]
}

data "aws_iam_policy_document" "workshop_tls" {
  statement {
    sid     = "TlsOnly"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.workshop.arn,
      "${aws_s3_bucket.workshop.arn}/*",
    ]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "workshop" {
  bucket = aws_s3_bucket.workshop.id
  policy = data.aws_iam_policy_document.workshop_tls.json

  depends_on = [aws_s3_bucket_public_access_block.workshop]
}

# La Lambda lit les deux canaux, et rien d'autre.
#
# `s3:ListBucket` n'ouvre aucun contenu : il fait répondre `404` à la lecture
# d'un canal pas encore publié, au lieu d'un `403` qui ressemblerait à un
# défaut de droits. Sans lui, chaque minute de canal vide écrirait une erreur.
data "aws_iam_policy_document" "lambda_workshop" {
  statement {
    sid     = "ReadChannels"
    actions = ["s3:GetObject"]
    resources = [
      "${aws_s3_bucket.workshop.arn}/lambda-atelier/*",
      "${aws_s3_bucket.workshop.arn}/lambda-atelier-essai/*",
    ]
  }
  statement {
    sid       = "TellMissingFromDenied"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.workshop.arn]
  }
}

resource "aws_iam_role_policy" "lambda_workshop" {
  name   = "ont-api-atelier"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_workshop.json
}

# La CI de déploiement lit ce qui est servi sur chaque canal, avant de
# remplacer le code : `deployer-backend.sh` embarque dans le zip le paquet lu
# dans S3, pour que le repli soit le servi du moment. Sans cette lecture, son
# cliquet trouverait S3 illisible et refuserait de déployer.
resource "aws_iam_role_policy" "ci_workshop" {
  name   = "ci-lire-l-atelier"
  role   = aws_iam_role.ci.id
  policy = data.aws_iam_policy_document.lambda_workshop.json
}

output "workshop_bucket" {
  description = "Le bucket des deux canaux de l'atelier — ONT_ATELIER_BUCKET pour publier."
  value       = aws_s3_bucket.workshop.bucket
}
