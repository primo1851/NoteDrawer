# Architecture
Approved direction, pending feasibility. SwiftUI presentation; UIKit input; Metal raster and compositing; Core Graphics vector geometry; Core Text typography; PencilKit initial handwriting; PDFKit; Vision recognition candidate; SQLite rebuildable index; Swift Concurrency and XCTest.

## Boundaries
GrimoireCore defines IDs, coordinates and commands. DocumentEngine owns page/layer/object semantics. CanvasEngine owns viewport and hit testing. BrushEngine owns stroke sampling and raster tiles. GeometryEngine owns guides and snapping. PencilEngine normalizes input. HandwritingEngine owns recognition. KnowledgeEngine indexes links. AssetEngine resolves assets. PersistenceEngine commits transactions and recovery. GrimoireUI consumes public interfaces; ImportExport translates formats. Engines must not depend on UI. Avoid cyclic dependencies; use protocols at boundaries. Start with fewer physical packages if Playgrounds integration demands it.

## Rendering
Input -> sample normalization -> stabilization -> raster/vector stroke -> layer compositor -> viewport -> display. Keep document coordinates independent of screen and camera. Tile raster surfaces; cache visible tiles and evict under memory pressure. Background indexing and saving must not block input. Serialize document mutations and snapshot immutable state for background jobs.

## Workflow
Apps/Grimoire-iPad (Xcode), Apps/Grimoire-Playgrounds, Packages/, Tests/, Documentation/, Prototypes/. Share portable Swift modules when supported. Preserve legacy prototype. Audit before reuse. Physical iPad validation is mandatory; no claim of API compatibility until tested.
