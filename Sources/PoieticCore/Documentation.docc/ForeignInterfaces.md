# Foreign Interfaces

Structures and functionality for interfacing with other systems.

See also: <doc:Persistence>

- Note: Older JSON formats (v0.1 and v0.2) use the legacy keys `planes` for composite versions and `snapshots` for object versions. The current v0.3 format uses `composites` and `objects`.

## Topics

### Raw Entities

- ``RawDesign``
- ``RawComposite``
- ``RawObject``
- ``RawTopology``
- ``RawNamedList``
- ``RawNamedReference``
- ``RawEntityID``

- ``SemanticVersion``

### Reading and Loading

- ``JSONDesignReader``
- ``DesignLoader``
- ``DesignLoaderError``
- ``RawDesignReaderError``

### Extracting and Writing

- ``DesignExtractor``
- ``JSONDesignWriter``
- ``RawDesignWriterError``

### Foreign Value

- ``VariantCodingError``

### CSV Reading and Writing

- ``CSVFormatter``
- ``CSVOptions``
- ``CSVReader``
- ``CSVWriter``
