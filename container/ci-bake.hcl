variable "WINE_BASE_REPO" {
  default = "ghcr.io/jelmer/rouvy-wine-base"
}

variable "ROUVY_TAGS" {
  default = "ghcr.io/jelmer/rouvy:local"
}

variable "PUBLISH_IMAGES" {
  type    = bool
  default = false
}

group "default" {
  targets = ["wine-base", "rouvy"]
}

target "wine-base" {
  dockerfile = "container/Containerfile.wine-base"
  tags       = ["${WINE_BASE_REPO}:latest"]
  cache-from = PUBLISH_IMAGES ? ["type=registry,ref=${WINE_BASE_REPO}:buildcache"] : []
  cache-to   = PUBLISH_IMAGES ? ["type=registry,ref=${WINE_BASE_REPO}:buildcache,mode=max"] : []
  output     = PUBLISH_IMAGES ? ["type=registry"] : ["type=cacheonly"]
}

target "rouvy" {
  dockerfile = "container/Containerfile"
  tags       = split(",", ROUVY_TAGS)
  output     = PUBLISH_IMAGES ? ["type=registry"] : ["type=cacheonly"]
  args = {
    WINE_BASE = "wine-base"
  }
  contexts = {
    wine-base = "target:wine-base"
  }
}
