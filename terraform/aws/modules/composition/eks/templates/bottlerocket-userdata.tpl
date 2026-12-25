[settings.kubernetes]
cluster-name = ${jsonencode(cluster_name)}
api-server = ${jsonencode(cluster_endpoint)}
cluster-certificate = ${jsonencode(cluster_ca)}
cluster-dns-ip = ${jsonencode(cidrhost(cluster_cidr, 10))}

[settings.host-containers.admin]
enabled = false
