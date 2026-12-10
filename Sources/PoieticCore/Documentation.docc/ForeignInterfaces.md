# Foreign Interfaces

Structures and functionality for interfacing with other systems.

See also: <doc:Persistence>

- Note: The raw interchange types and the reader/loader/writer APIs use the legacy vocabulary: `plane` means composite version and `snapshot` means object version. The names are kept until the interchange format is migrated.

## Topics

### Raw Entities

- ``RawDesign``
- ``RawPlane``
- ``RawSnapshot``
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
