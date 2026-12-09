variable "domain_name" {
  type = string
  default = "penpot.datasektionen.se"
}

job "penpot" {
  namespace = "default"

  group "penpot" {
    network {
      port "http" {
        to = "8080"
      }
      port "backend" {
        to = "6060"
      }
      port "admin" {
        to = "3000"
      }
      port "export" {
        to = "6061"
      }
      port "valkey" {}
    }

    service {
      name = "penpot"
      port = "http"
      provider = "nomad"
      tags = [
        "traefik.enable=true",
        "traefik.http.routers.penpot.rule=Host(`${var.domain_name}`)",
        "traefik.http.routers.penpot.tls.certresolver=default"
      ]
    }

    service {
      name = "penpot-backend"
      port = "backend"
      provider = "nomad"
    }

    service {
      name = "penpot-admin"
      port = "admin"
      provider = "nomad"
    }

    service {
      name = "penpot-export"
      port = "export"
      provider = "nomad"
    }

    service {
      name = "valkey"
      port = "valkey"
      provider = "nomad"
    }

    volume "penpot" {
      type      = "host"
      source    = "penpot"
    }

    task "penpot" {
      driver = "docker"

      config {
        image = "penpotapp/frontend:2.18"
        ports = ["http"]
      }

      volume_mount {
        volume      = "penpot"
        destination = "/opt/data/assets"
      }

      template {
        data = <<EOF
{{ range nomadService "penpot-backend" }}
PENPOT_BACKEND_URI=http://{{ .Address }}:{{ .Port }}
{{ end }}
{{ range nomadService "penpot-admin" }}
PENPOT_ADMIN_CONSOLE_URI=http://{{ .Address }}:{{ .Port }}
{{ end }}
{{ range nomadService "penpot-export" }}
PENPOT_EXPORTER_URI=http://{{ .Address }}:{{ .Port }}
{{ end }}

PENPOT_DISABLE_IPV6_LISTEN="true"

PENPOT_FLAGS=disable-email-verification enable-prepl-server enable-admin-console disable-registration disable-login-with-password enable-login-with-oidc enable-oidc-registration
PENPOT_PUBLIC_URI=https://${var.domain_name}
PENPOT_HTTP_SERVER_MAX_BODY_SIZE=367001600
PENPOT_HTTP_SERVER_MAX_MULTIPART_BODY_SIZE=367001600

PENPOT_OIDC_NAME="Datasektionen SSO"
EOF
        destination = "local/.env"
        env = true
      }

      resources {
        memory = 512
      }
    }

    task "penpot-backend" {
      driver = "docker"

      config {
        image = "penpotapp/backend:2.18"
        ports = ["backend"]
      }

      volume_mount {
        volume      = "penpot"
        destination = "/opt/data/assets"
      }

      template {
        data = <<EOF
{{ range nomadService "penpot-admin" }}
PENPOT_ADMIN_CONSOLE_URI=http://{{ .Address }}:{{ .Port }}
{{ end }}

{{ range nomadService "valkey" }}
PENPOT_REDIS_URI=redis://{{ .Address }}:{{ .Port }}/0
{{ end }}

{{ with nomadVar "nomad/jobs/penpot" }}
# PENPOT_SMTP_USERNAME={{ .smtp_user }}
# PENPOT_SMTP_PASSWORD={{ .smtp_password }}
PENPOT_SECRET_KEY={{ .app_key }}
PENPOT_DATABASE_PASSWORD={{ .db_password }}
PENPOT_OIDC_CLIENT_SECRET={{ .oidc_secret }}
{{ end }}

PENPOT_FLAGS=disable-email-verification enable-prepl-server enable-admin-console disable-registration disable-login-with-password enable-login-with-oidc enable-oidc-registration
PENPOT_PUBLIC_URI=https://${var.domain_name}
PENPOT_HTTP_SERVER_MAX_BODY_SIZE=367001600
PENPOT_HTTP_SERVER_MAX_MULTIPART_BODY_SIZE=367001600

PENPOT_DATABASE_URI=postgresql://postgres.dsekt.internal/penpot
PENPOT_DATABASE_USERNAME=penpot

PENPOT_OBJECTS_STORAGE_BACKEND=fs
PENPOT_OBJECTS_STORAGE_FS_DIRECTORY=/opt/data/assets

PENPOT_TELEMETRY_ENABLED="false"

PENPOT_SMTP_DEFAULT_FROM=no-reply-penpot@datasektionen.se
PENPOT_SMTP_DEFAULT_REPLY_TO=no-reply-penpot@datasektionen.se
PENPOT_SMTP_HOST=email-smtp.eu-north-1.amazonaws.com
PENPOT_SMTP_PORT=2465
PENPOT_SMTP_TLS="true"
PENPOT_SMTP_SSL="true"

PENPOT_OIDC_CLIENT_ID=penpot
PENPOT_OIDC_BASE_URI="https://sso.datasektionen.se/op"
PENPOT_OIDC_AUTH_URI="https://sso.datasektionen.se/op/authorize"
PENPOT_OIDC_TOKEN_URI="https://sso.datasektionen.se/op/oauth/token"
PENPOT_OIDC_USER_URI="https://sso.datasektionen.se/op/userinfo"
PENPOT_OIDC_JWKS_URI="https://sso.datasektionen.se/op/keys"
EOF
        destination = "local/.env"
        env = true
      }

			resources {
        memory = 1024
      }
    }

    task "penpot-admin" {
      driver = "docker"

      config {
        image = "penpotapp/admin-console:2.18"
        ports = ["admin"]
      }

      template {
        data = <<EOF
{{ range nomadService "penpot" }}
PENPOT_INTERNAL_URI=http://{{ .Address }}:{{ .Port }}
{{ end }}

{{ with nomadVar "nomad/jobs/penpot" }}
PENPOT_DATABASE_PASSWORD={{ .db_password }}
PENPOT_SECRET_KEY={{ .app_key }}
{{ end }}

PENPOT_DATABASE_URI=postgresql://postgres.dsekt.internal/penpot
PENPOT_DATABASE_USERNAME=penpot
PENPOT_PUBLIC_URI=https://${var.domain_name}
EOF
        destination = "local/.env"
        env = true
      }

      resources {
        memory = 256
      }
    }

    task "penpot-export" {
      driver = "docker"

      config {
        image = "penpotapp/exporter:2.18"
        ports = ["export"]
      }

      template {
        data = <<EOF
{{ range nomadService "penpot" }}
PENPOT_INTERNAL_URI=http://{{ .Address }}:{{ .Port }}
{{ end }}

{{ range nomadService "valkey" }}
PENPOT_REDIS_URI=redis://{{ .Address }}:{{ .Port }}/0
{{ end }}

{{ with nomadVar "nomad/jobs/penpot" }}
PENPOT_SECRET_KEY={{ .app_key }}
{{ end }}

PENPOT_FLAGS=disable-email-verification enable-prepl-server enable-admin-console disable-registration disable-login-with-password enable-login-with-oidc enable-oidc-registration
PENPOT_PUBLIC_URI=https://${var.domain_name}
EOF
        destination = "local/.env"
        env = true
      }

      resources {
        memory = 256
      }
    }

    task "valkey" {
      driver = "docker"

      config {
        image = "valkey/valkey:8.1"
        ports = ["valkey"]
      }

      template {
        data = <<EOF
{{ range nomadService "valkey" }}
VALKEY_EXTRA_FLAGS=--maxmemory 128mb --maxmemory-policy volatile-lfu --port {{ .Port }} --bind 0.0.0.0
{{ end }}
EOF
        destination = "local/.env"
        env = true
      }
    }
  }
}
