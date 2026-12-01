#if os(anyAppleOS)
import Foundation
import BSWFoundation
import Testing

struct ProgressObserverTests {
    
    @Test(.timeLimit(.minutes(1)))
    @MainActor
    func progressObserving() async {
        var sut: ProgressObserver!
        weak var weakSUT: ProgressObserver?

        await confirmation(expectedCount: 2) { confirmation in
            let (updates, continuation) = AsyncStream<Int64>.makeStream()
            defer { continuation.finish() }
            var iterator = updates.makeAsyncIterator()

            let progress = Progress(totalUnitCount: 2)
            progress.completedUnitCount = 0
            sut = ProgressObserver(progress: progress) {
                confirmation()
                continuation.yield($0.completedUnitCount)
            }
            weakSUT = sut
            // Wait for delivery before mutating the shared Progress again.
            progress.completedUnitCount = 1
            #expect(await iterator.next() == 1)
            progress.completedUnitCount = 2
            #expect(await iterator.next() == 2)
        }

        sut = nil

        #expect(weakSUT == nil) //This is to test that it is indeed dealloc
    }
}
#endif
