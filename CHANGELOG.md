# :arrows_clockwise: Microsoft Hyper-V As Built Report Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

##### This project is community maintained and has no sponsorship from Microsoft, its employees or any of its affiliates.

## [0.4.4] - 2026-12-10

### Added

- Boot storage per host (InfoLevel Host 2): boot and system disk with number, model, bus type, size, partition style, firmware and health, plus its volumes with file system, size and free space

## [0.4.3] - 2026-12-10

### Added

- Host virtual network adapters show the IPv4 MTU of the interface

### Fixed

- Hypervisor scheduler showed "Unknown" when the boot event had already been overwritten (long uptime). The module now reads an explicit boot setting (bcdedit) and otherwise shows the Windows default of the build, marked as such
- RDMA type of physical adapters is only shown for adapters with RDMA enabled; it is a driver setting that also exists on disabled adapters
- Non-printable characters are removed from disk firmware versions

## [0.4.2] - 2026-12-09

### Fixed

- With `-UseInteractiveAuth` the WinRM sessions failed on domain-joined admin machines with "Default credentials with Negotiate over HTTP can be used only if the target machine is part of the TrustedHosts list". Without a credential the module now uses `Default` authentication instead of `Negotiate`, so WinRM uses Kerberos for the current identity and no client setting has to change

## [0.4.1] - 2026-12-09

### Fixed

- A target that cannot be documented (connection or discovery failure) is now named in the report with the reason, instead of exporting an empty document with only the warning on the console

## [0.4.0] - 2026-12-02

### Added

- Cluster configuration shows the IP addresses of the cluster name (IP resources of the core cluster group) with prefix length, marked as DHCP or with their state when not online; multi-subnet clusters list one address per subnet

## [0.3.0] - 2026-11-28

### Added

- SMB storage section for Hyper-V over SMB (topology `SMB`): shares that hold virtual machines, virtual disks or the default paths with dialect, continuous availability, encryption and signing of the connection; SMB client configuration, SMB Multichannel connections and constraints; SMB client network interfaces for SMB Direct. InfoLevel 2 adds link speeds and SMB bandwidth limits. New InfoLevel key `StorageSMB` and health checks `StorageSMB.ContinuousAvailability`, `StorageSMB.Dialect`, `StorageSMB.Multichannel` and `StorageSMB.SmbDirect`
- `New-AsBuiltReport -UseInteractiveAuth` is supported: the sessions use the account of the current session (Kerberos) instead of a credential

### Fixed

- Status and setting values reported by Windows (for example `Healthy`, `Up`, `NotInitiated`, `Running`, `Mirror`, `Minor failure`, `FileSystemRedirected`) are translated in non-English reports; English reports show the values unchanged

## [0.2.1] - 2026-11-25

### Fixed

- The workflows use actions/checkout v5, actions/upload-artifact v5 and actions/stale v10, which run on Node.js 24 (Node.js 20 is deprecated on GitHub runners)

## [0.2.0] - 2026-11-25

### Added

- Health checks for members of SET switches that are not up and for SET teams with different link speeds, for clusters where a node that is up owns no roles while another node runs them (paused nodes are ignored) with a note when all Cluster Shared Volumes have the same owner, and for hosts that use CredSSP for live migration; new keys `Networking.SetMemberState`, `Networking.SetMemberLinkSpeed`, `Cluster.RoleDistribution` and `LiveMigration.CredSSP`
- Note when live migration uses SMB but no adapter on a live migration network has RDMA enabled

### Fixed

- The RDMA health check rated management and live migration adapters: storage networks are now the Cluster only networks that carry RDMA, the interfaces of SMB multichannel constraints and RDMA host vNICs; Cluster and client networks are never rated, and a host that uses RDMA on one storage path is not reported. Findings for host vNICs are shown below the host vNIC table
- Live migration deviations name the value of every host (e.g. `Authentication: CredSSP (node01), Kerberos (node02)`)
- Node consistency: the reference column is named `Reference`, and switches, host vNICs, RDMA and traffic classes are shown as readable values
- The storage pool heading and caption use the cluster as object like all other tables; the pool name is shown in the table
- S2D configuration shows `No cache devices (single media type)` instead of the cache settings when the pool has no cache devices
- Cluster Shared Volumes show the free space with size and percentage in one column
- The introduction of the Hyper-V Hosts section no longer says that the network adapters are documented by the Windows report

## [0.1.0] - 2026-11-25

### Added

- Initial module scaffold from the AsBuiltReport Plaster template (Windows PowerShell 5.1)
- Target discovery: failover cluster name, cluster node or standalone host (FQDN); cluster nodes are discovered automatically and each cluster is documented once
- Read-only WinRM data collection with one session per node; configurable authentication, SSL and port
- Environment type detection (standalone, 3-tier shared block storage, Storage Spaces Direct, Azure Local, SMB, mixed) with optional manual override
- `Environment Type` section with detection evidence (InfoLevel 2)
- `Cluster Overview` section with cluster configuration and node summary including OS build per node
- Health checks for node reachability, Hyper-V role, node state and OS build consistency between nodes
- `Cluster Quorum` section with quorum model, witness (disk, file share or cloud) and the assigned and current vote of every node; node votes are no longer listed in the cluster overview
- Health checks for a missing quorum witness (critical for two voting nodes), a witness that is not online, a file share witness hosted by a virtual machine of the same cluster and disabled dynamic quorum
- `Cluster Networks` section with role, state, subnets and live migration use of every cluster network, and the network interfaces of every node
- Health checks for cluster networks and interfaces that are not up and for clusters with fewer than two networks for cluster communication
- `Live Migration` section with the cluster settings (networks, parallel migrations, SMB bandwidth limit) and the Hyper-V live migration settings of every host, also for standalone hosts; new `InfoLevel.LiveMigration`
- Health checks for clusters that exclude every network from live migration, hosts with live migration disabled and live migration settings that differ between hosts
- `Cluster Roles` section with the roles per node (InfoLevel 1) and the type, owner node, state, priority, preferred owners and failover settings of every clustered role (InfoLevel 2)
- `Cluster Shared Volumes` section with path, owner, state, I/O mode per node, capacity and free space
- `Cluster-Aware Updating` section with the self-updating role, its schedule and options and the last updating run
- `Hyper-V Hosts` section with the Hyper-V specific host settings that AsBuiltReport.Microsoft.Windows does not cover: hypervisor scheduler, virtualization-based security and running security services, Secure Boot, TPM, VM configuration versions, enhanced session mode, GPU partitioning, Discrete Device Assignment and virtual Fibre Channel SANs; InfoLevel 2 adds the hardware (manufacturer, model, serial number, BIOS, processors, memory) and the network adapter drivers of every host; new `InfoLevel.Host`
- Health checks for hosts with the classic hypervisor scheduler and SMT and for hosts with Secure Boot disabled
- `Virtual Networking` section with virtual switches including Switch Embedded Teaming, host vNICs with VLAN, RDMA and team mapping, physical adapters with RDMA and jumbo frames, and Data Center Bridging (PFC, traffic classes, QoS policies); new `InfoLevel.Networking`
- Health checks for SET switches without Hyper-V port load balancing, Storage Spaces Direct hosts without RDMA on a cluster network, disabled RDMA on adapters that carry storage traffic, RoCE without PFC, DCBX willing mode, SMB or cluster QoS policies without an ETS traffic class and RDMA host vNICs without team mapping
- `Storage Spaces Direct` section with S2D configuration and cache, storage pool with capacity and recommended reserve, physical disks per node, virtual disks with resiliency and tiers, fault domains, storage jobs and Health Service faults; new `InfoLevel.StorageS2D`
- Health checks for unhealthy storage pools, physical disks and virtual disks, a pool reserve below one capacity drive per node, running storage jobs and Health Service faults
- `Shared Block Storage` section for 3-tier environments with iSCSI sessions and portals, Fibre Channel ports, Multipath I/O settings, shared disks with their number of paths and the cluster disks; new `InfoLevel.Storage3Tier`
- Health checks for shared disks with a single path or without Multipath I/O, iSCSI sessions that are not connected or not persistent and cluster disks that are not online
- `Node Consistency` section that compares operating system, hotfixes, hardware, Hyper-V settings, networking, storage and installed features between the nodes, with the deviations and (InfoLevel 2) the full comparison per category; new `InfoLevel.Consistency` and one health check per category
- Optional `Virtual Machines` inventory with host, state, generation and version, processors, memory, virtual hard disks, network and checkpoints, and (InfoLevel 2) the details, disks and network adapters of every virtual machine; new `InfoLevel.VirtualMachines` (0 by default)
- Health checks for virtual machines with checkpoints, virtual machines on cluster nodes that are not clustered, configuration versions below the host default and network adapters without a virtual switch
- Health checks for failed or partially online roles, Cluster Shared Volumes that are not online, use redirected I/O (ReFS is expected and ignored) or run out of free space, a missing or offline CAU self-updating role and a failed last CAU run
- Detection evidence for the Hyper-V role per host, physical disk resources, Cluster Shared Volumes, Scale-Out File Server roles and SMB shares that hold virtual hard disks
- Readable values for the cluster functional level and the auto balancer mode and level
- `Health Check Summary` at the end of every cluster or host with all health check findings (area, severity, finding, recommendation) in one table; finding and recommendation are separate texts in the language files
- en-US and de-DE language files; fixed wording in the detection evidence is translated as well
- PowerShell 7 support on Windows (Windows PowerShell 5.1 remains supported); PSScriptAnalyzer checks the syntax for both versions
- Pester tests for the environment classification, report configuration, report conventions and localization data

### Fixed

- The RDMA health check reported the members of management and VM switches although dedicated adapters carried the storage traffic; only adapters on cluster networks and SET members below RDMA host vNICs are rated now
- Traffic classes with strict priority were shown with an empty bandwidth
- Virtual disks created with storage tiers showed no provisioning type
- Fibre Channel disks and initiator ports were not detected because the Storage module reports `FibreChannel`, not `Fibre Channel`
- Clustered Storage Spaces volumes (bus type `Spaces`) are now counted as S2D or shared SAS evidence
- Node names are spelled the same way in all sections (taken from the cluster)
- Empty fault domain levels (e.g. `Rack:`) are no longer shown
- The OS build of each node is collected once during discovery instead of a second time for the cluster overview
- `Invoke-Tests.ps1` now fails when a test file fails during discovery, and pins Pester to 5.x
- The code coverage summary of `Invoke-Tests.ps1` used Pester 4 property names and failed the pwsh job of the Pester workflow
- The Pester workflow uses Pester 5.x and AsBuiltReport.Core 1.6.4 and runs on Windows only
- The Pester workflow file was rejected by GitHub because step-level `shell` does not accept matrix expressions; the shell is now set in the job defaults
