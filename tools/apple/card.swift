// What this Mac's graphics card can do (swift tools/apple/card.swift)
import Metal

for d in MTLCopyAllDevices() {
	var families: [String] = []
	for (name, n) in [("apple", 1000), ("mac", 2000), ("common", 3000)] {
		for k in 1...10 {
			if let f = MTLGPUFamily(rawValue: n + k), d.supportsFamily(f) { families.append("\(name)\(k)") }
		}
	}
	if let f = MTLGPUFamily(rawValue: 5001), d.supportsFamily(f) { families.append("metal3") }
	print("CARD \(d.name): \(families.joined(separator: " "))")
	print("CARD argument buffers tier \(d.argumentBuffersSupport.rawValue + 1), pictures read and written tier \(d.readWriteTextureSupport.rawValue)")
	print("CARD memory it likes to stay under \(d.recommendedMaxWorkingSetSize / 1048576) MB, threads in a group at most \(d.maxThreadgroupMemoryLength) bytes")
	print("CARD counters: \((d.counterSets ?? []).map { $0.name }.joined(separator: " "))")
}
