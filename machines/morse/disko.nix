{
  boot.zfs.devNodes = "/dev/disk/by-partuuid";

  disko.devices = {
    disk.main = {
      type = "disk";
      device = "/dev/vda";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            size = "4096M";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [ "umask=0077" ];
            };
          };
          swap = {
            size = "16G";
            content = {
              type = "swap";
            };
          };
          zfs = {
            size = "100%";
            content = {
              type = "zfs";
              pool = "blitz";
            };
          };
        };
      };
    };

    zpool.blitz = {
      type = "zpool";

      options = {
        ashift = "12";
      };

      rootFsOptions = {
        mountpoint = "none";
        atime = "off";
        acltype = "posix";
        xattr = "sa";
        "com.sun:auto-snapshot" = "false";
      };

      datasets = {

        root = {
          type = "zfs_fs";
          mountpoint = "/";
          options.mountpoint = "/";
          options.compression = "lz4";
          options."com.sun:auto-snapshot" = "false";
        };

        home = {
          type = "zfs_fs";
          mountpoint = "/home";
          options.mountpoint = "/home";
          options.compression = "zstd";
          options."com.sun:auto-snapshot" = "true";
        };

        nix = {
          type = "zfs_fs";
          mountpoint = "/nix";
          options.mountpoint = "/nix";
          options.compression = "zstd";
          options."com.sun:auto-snapshot" = "false";
        };

        root_home = {
          type = "zfs_fs";
          mountpoint = "/root";
          options.mountpoint = "/root";
          options.compression = "zstd";
          options."com.sun:auto-snapshot" = "true";
        };

        tmp = {
          type = "zfs_fs";
          mountpoint = "/tmp";
          options.mountpoint = "/tmp";
          options.compression = "lz4";
          options."com.sun:auto-snapshot" = "false";
        };

        var = {
          type = "zfs_fs";
          mountpoint = "/var";
          options.mountpoint = "/var";
          options.compression = "lz4";
          options."com.sun:auto-snapshot" = "true";
        };

        apps = {
          type = "zfs_fs";
          # mountpoint = "none"; # can't / doesn't need to be set explicitly in disko
          options.mountpoint = "none";
          options.compression = "lz4";
          options."com.sun:auto-snapshot" = "true";
        };
      };
    };
  };
}
