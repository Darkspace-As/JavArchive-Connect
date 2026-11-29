# Architecture

v0.0.1 uses a dependency-free Python core and loopback health service. Future FastAPI transport, storage, UI and exporters must depend on independent contracts rather than JavArchive internals. SDK currently declares only Record, StoragePolicy, ImportAdapter, StorageAdapter and ExportAdapter. No external access or storage is implemented. All real source integrations require authorization and separate review. A future service must enforce authentication and data isolation before any non-loopback use.
