ui            = true
cluster_name  = "goyangi-nas-openbao"
api_addr      = "https://bao.goyangi.io"
cluster_addr  = "http://127.0.0.1:8201"
disable_mlock = true

storage "raft" {
  path    = "/openbao/data"
  node_id = "nas-openbao-1"
}

listener "tcp" {
  address                          = "0.0.0.0:8200"
  cluster_address                  = "127.0.0.1:8201"
  tls_disable                      = true
  x_forwarded_for_authorized_addrs = "192.168.42.0/24,10.42.0.0/16,10.43.0.0/16,172.16.7.0/24"
}

seal "static" {
  current_key_id = "goyangi-v1"
  current_key    = "env://OPENBAO_STATIC_SEAL_KEY"
}

audit "file" "default" {
  options {
    file_path = "stdout"
  }
}
