terraform {
  required_version = ">= 1.5.0"
  required_providers {
    cloudflare = {
      source  = "opentofu/cloudflare"
      version = "5.30.0"
    }
  }
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

variable "cloudflare_api_token" {
  type      = string
  sensitive = true
}

variable "account_id" {
  type = string
}

variable "zone_id" {
  type = string
}

import {
  to = cloudflare_dns_record.migadu_mx_primary
  id = "${var.zone_id}/d8d214041edd97c69cf4d3c19e4b64b4"
}
resource "cloudflare_dns_record" "migadu_mx_primary" {
  zone_id  = var.zone_id
  name     = "goyangi.io"
  type     = "MX"
  content  = "aspmx1.migadu.com"
  priority = 10
  ttl      = 1
  proxied  = false
}

import {
  to = cloudflare_dns_record.migadu_mx_secondary
  id = "${var.zone_id}/32f07231bba2781664fbdbb8fc74fbcf"
}
resource "cloudflare_dns_record" "migadu_mx_secondary" {
  zone_id  = var.zone_id
  name     = "goyangi.io"
  type     = "MX"
  content  = "aspmx2.migadu.com"
  priority = 20
  ttl      = 1
  proxied  = false
}

import {
  to = cloudflare_dns_record.migadu_wildcard_mx_primary
  id = "${var.zone_id}/8143337ffcaffa8173942cf7745da199"
}
resource "cloudflare_dns_record" "migadu_wildcard_mx_primary" {
  zone_id  = var.zone_id
  name     = "*.goyangi.io"
  type     = "MX"
  content  = "aspmx1.migadu.com"
  priority = 10
  ttl      = 1
  proxied  = false
}

import {
  to = cloudflare_dns_record.migadu_wildcard_mx_secondary
  id = "${var.zone_id}/84ee1934bfecc8d712de5610b90e3486"
}
resource "cloudflare_dns_record" "migadu_wildcard_mx_secondary" {
  zone_id  = var.zone_id
  name     = "*.goyangi.io"
  type     = "MX"
  content  = "aspmx2.migadu.com"
  priority = 20
  ttl      = 1
  proxied  = false
}

import {
  to = cloudflare_dns_record.migadu_dkim_1
  id = "${var.zone_id}/6bd718696ce8c8e8667239cf140ca3d6"
}
resource "cloudflare_dns_record" "migadu_dkim_1" {
  zone_id = var.zone_id
  name    = "key1._domainkey.goyangi.io"
  type    = "CNAME"
  content = "key1.goyangi.io._domainkey.migadu.com"
  ttl     = 1
  proxied = false
}

import {
  to = cloudflare_dns_record.migadu_dkim_2
  id = "${var.zone_id}/07066413dd66ffe9db30eb031caea657"
}
resource "cloudflare_dns_record" "migadu_dkim_2" {
  zone_id = var.zone_id
  name    = "key2._domainkey.goyangi.io"
  type    = "CNAME"
  content = "key2.goyangi.io._domainkey.migadu.com"
  ttl     = 1
  proxied = false
}

import {
  to = cloudflare_dns_record.migadu_dkim_3
  id = "${var.zone_id}/6cadcc24bc4c53898dadbadd34ad11e4"
}
resource "cloudflare_dns_record" "migadu_dkim_3" {
  zone_id = var.zone_id
  name    = "key3._domainkey.goyangi.io"
  type    = "CNAME"
  content = "key3.goyangi.io._domainkey.migadu.com"
  ttl     = 1
  proxied = false
}

import {
  to = cloudflare_dns_record.migadu_spf
  id = "${var.zone_id}/dc783ac9a56337c82e6c2a14e73544f0"
}
resource "cloudflare_dns_record" "migadu_spf" {
  zone_id = var.zone_id
  name    = "goyangi.io"
  type    = "TXT"
  content = "v=spf1 include:spf.migadu.com -all"
  ttl     = 1
  proxied = false
}

import {
  to = cloudflare_dns_record.migadu_dmarc
  id = "${var.zone_id}/fe46fb4d643cb3f11db358f3776d2fa1"
}
resource "cloudflare_dns_record" "migadu_dmarc" {
  zone_id = var.zone_id
  name    = "_dmarc.goyangi.io"
  type    = "TXT"
  content = "v=DMARC1; p=quarantine;"
  ttl     = 1
  proxied = false
}

import {
  to = cloudflare_dns_record.migadu_verification
  id = "${var.zone_id}/906a8d644b5445b6d6f50b62d34e8f04"
}
resource "cloudflare_dns_record" "migadu_verification" {
  zone_id = var.zone_id
  name    = "goyangi.io"
  type    = "TXT"
  content = "hosted-email-verify=og5cghmg"
  ttl     = 1
  proxied = false
}

import {
  to = cloudflare_r2_bucket.assets
  id = "${var.account_id}/assets/default"
}
resource "cloudflare_r2_bucket" "assets" {
  account_id = var.account_id
  name       = "assets"
}

import {
  to = cloudflare_r2_bucket.kopiur
  id = "${var.account_id}/kopiur/default"
}
resource "cloudflare_r2_bucket" "kopiur" {
  account_id = var.account_id
  name       = "kopiur"
}

import {
  to = cloudflare_r2_bucket.cloudnative_pg
  id = "${var.account_id}/cloudnative-pg/default"
}
resource "cloudflare_r2_bucket" "cloudnative_pg" {
  account_id = var.account_id
  name       = "cloudnative-pg"
}

import {
  to = cloudflare_r2_bucket.hermes_sessions
  id = "${var.account_id}/hermes-sessions/default"
}
resource "cloudflare_r2_bucket" "hermes_sessions" {
  account_id = var.account_id
  name       = "hermes-sessions"
}

resource "cloudflare_r2_bucket" "openbao" {
  account_id = var.account_id
  name       = "openbao"
}

variable "cloudflare_tunnel_id" {
  type = string
}

resource "cloudflare_dns_record" "openbao" {
  zone_id = var.zone_id
  name    = "bao.goyangi.io"
  type    = "CNAME"
  content = "${var.cloudflare_tunnel_id}.cfargotunnel.com"
  ttl     = 1
  proxied = true
}
