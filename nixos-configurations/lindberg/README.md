# Host: Lindberg

## Operations {#\_operations}

Reboot requires passphrase:

```bash
# Get passphrase
sops decrypt --extract '["system"]["hdd"]' private/nixos-configurations/lindberg/secrets.sops.yaml

# Insert passphrase:
ssh -o RequestTTY=force -p 2222 root@lindberg.riedbach-ext.net.qo.is
```

## Hardware

- [Mainboard Manual](docs/X570Pro4-mainboard-manual.pdf)

### Front / Back

#### Front Overview

![](docs/front_full.jpg)

#### Front PCIE

![](docs/front_pcie_overview.jpg)
![](docs/front_pcie_ssd.jpg)

#### Front Cables

![](docs/front_cables.jpg)

#### Back

![](docs/back_overview.jpg)

### HDDs

![](docs/back_hdds.jpg)

#### HDD (0)

![](docs/hdd_0.jpg)

#### HDD (1)

![](docs/hdd_1.jpg)

#### HDD (3)

![](docs/hdd_3.jpg)

#### zvtaa02h

![](docs/hdd_zvtaa02h.jpg)

#### zvtaeypl

![](docs/hdd_zvtaeypl.jpg)

### SSD left

![](docs/ssd_1_left.jpg)

### SSD (M2)

![](docs/ssd_m2.jpg)
