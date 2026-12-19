import Foundation

func imageCacheBudgetTest() {
    // KAN-75: book pictures are capped by bytes, a tenth of memory between 48 and 384 MB.
    let mb = 1024 * 1024
    precondition(ImageCacheBudget.bytes(physicalMemory: 2 * 1024 * 1024 * 1024) == 2 * 1024 * 1024 * 1024 / 10)
    precondition(ImageCacheBudget.bytes(physicalMemory: 16 * 1024 * 1024 * 1024) == 384 * mb)
    precondition(ImageCacheBudget.bytes(physicalMemory: 256 * 1024 * 1024) == 48 * mb)
    precondition(ImageCacheBudget.cost(width: 1000, height: 500, scale: 2) == 8_000_000)
    precondition(ImageCacheBudget.cost(width: 1000, height: 500, scale: 1) == 2_000_000)
    precondition(ImageCacheBudget.cost(width: .nan, height: 10, scale: 1) == 0 && ImageCacheBudget.cost(width: 0, height: 10, scale: 1) == 0)
    // Sixty full-page pictures no longer fit: the old count-only limit allowed about 1.9 GB.
    let page = ImageCacheBudget.cost(width: 1400, height: 2000, scale: 3)
    precondition(page * 60 > 1_000_000_000 && page * 60 > ImageCacheBudget.ceiling)
    print("PASS: book picture cache is capped by bytes")
}
