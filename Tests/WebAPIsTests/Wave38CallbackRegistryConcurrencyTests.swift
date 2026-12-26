import Foundation
import Testing

@testable import WebAPIs

private final class LockedCounter: @unchecked Sendable {
  private let lock = NSLock()
  private var storage = 0

  @discardableResult
  func increment() -> Int {
    lock.lock()
    defer { lock.unlock() }
    storage += 1
    return storage
  }

  var value: Int {
    lock.lock()
    defer { lock.unlock() }
    return storage
  }
}

private final class LockedBox<Value: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var storage: Value

  init(_ initial: Value) {
    self.storage = initial
  }

  func get() -> Value {
    lock.lock()
    defer { lock.unlock() }
    return storage
  }

  func set(_ newValue: Value) {
    lock.lock()
    defer { lock.unlock() }
    storage = newValue
  }
}

@Suite(.serialized)
struct Wave38CallbackRegistryConcurrencyTests {
  // MARK: - Finding #9: Atomic one-shot invocation under concurrent racing tasks

  @Test func concurrentOneShotInvocationsExecuteExactlyOnce() async {
    let callbackCount = 500
    let racersPerCallback = 6

    let entries: [(id: Int32, counter: LockedCounter)] = (0..<callbackCount).map { _ in
      let counter = LockedCounter()
      let id = CallbackRegistry.registerOnce { _ in
        counter.increment()
      }
      return (id, counter)
    }

    for entry in entries {
      #expect(CallbackRegistry.contains(entry.id))
    }

    for entry in entries {
      let id = entry.id
      await withTaskGroup(of: Void.self) { group in
        for _ in 0..<racersPerCallback {
          group.addTask {
            CallbackRegistry.invoke(id, .empty)
          }
        }
      }
    }

    for entry in entries {
      #expect(entry.counter.value == 1)
      #expect(!CallbackRegistry.contains(entry.id))
    }
  }

  // MARK: - Finding #9: Concurrent registration and unregistration stress test

  @Test func concurrentRegistrationAndUnregistrationYieldsDistinctIDs() async {
    let workerCount = 8
    let registrationsPerWorker = 500
    let expectedTotal = workerCount * registrationsPerWorker

    let idBatches: [[Int32]] = await withTaskGroup(of: [Int32].self) { group in
      for _ in 0..<workerCount {
        group.addTask {
          var ids: [Int32] = []
          ids.reserveCapacity(registrationsPerWorker)
          for _ in 0..<registrationsPerWorker {
            let id = CallbackRegistry.register { _ in }
            ids.append(id)
          }
          return ids
        }
      }

      var batches: [[Int32]] = []
      batches.reserveCapacity(workerCount)
      for await batch in group {
        batches.append(batch)
      }
      return batches
    }

    let allIDs = idBatches.flatMap { $0 }
    #expect(allIDs.count == expectedTotal)
    #expect(Set(allIDs).count == expectedTotal)

    for id in allIDs {
      #expect(id >= 0)
      #expect(CallbackRegistry.contains(id))
    }

    await withTaskGroup(of: Void.self) { group in
      for batch in idBatches {
        group.addTask {
          for id in batch {
            CallbackRegistry.unregister(id)
          }
        }
      }
    }

    for id in allIDs {
      #expect(!CallbackRegistry.contains(id))
    }
  }

  // MARK: - Finding #9: Re-entrant one-shot invoke & register without deadlock or double fire

  @Test func reentrantOneShotCallbackNeitherDeadlocksNorFiresTwice() {
    let outerInvocations = LockedCounter()
    let nestedInvocations = LockedCounter()
    let sameIDBox = LockedBox<Int32>(-1)
    let nestedIDBox = LockedBox<Int32>(-1)
    let containedDuringBody = LockedBox<Bool?>(nil)

    let oneShotID = CallbackRegistry.registerOnce { payload in
      outerInvocations.increment()

      let ownID = sameIDBox.get()
      containedDuringBody.set(CallbackRegistry.contains(ownID))

      // Re-entrantly invoking the same one-shot ID must not deadlock or fire again.
      CallbackRegistry.invoke(ownID, payload)

      // Re-entrantly registering and invoking another callback must not deadlock.
      let nestedID = CallbackRegistry.registerOnce { nestedPayload in
        if nestedPayload.equals("nested") {
          nestedInvocations.increment()
        }
      }
      nestedIDBox.set(nestedID)
      CallbackRegistry.invoke(nestedID, CallbackString("nested"))
    }

    sameIDBox.set(oneShotID)
    #expect(CallbackRegistry.contains(oneShotID))

    CallbackRegistry.invoke(oneShotID, CallbackString("outer"))

    #expect(containedDuringBody.get() == false)
    #expect(outerInvocations.value == 1)
    #expect(nestedInvocations.value == 1)
    #expect(!CallbackRegistry.contains(oneShotID))

    let nestedID = nestedIDBox.get()
    #expect(nestedID >= 0)
    #expect(nestedID != oneShotID)
    #expect(!CallbackRegistry.contains(nestedID))
  }

  // MARK: - Wrap-around ID allocation & lock-free closure release on unregister

  @Test func idAllocationWrapsSafelyAtInt32MaxAndSkipsOccupiedKeys() {
    let registry = CallbackRegistry(initialNextID: 0)
    let zeroHits = LockedCounter()
    let oneHits = LockedCounter()
    let maxHits = LockedCounter()
    let twoHits = LockedCounter()

    let id0 = registry.registerEntry({ _ in zeroHits.increment() }, once: false)
    let id1 = registry.registerEntry({ _ in oneHits.increment() }, once: false)
    #expect(id0 == 0)
    #expect(id1 == 1)

    registry.setNextID(Int32.max)
    let idMax = registry.registerEntry({ _ in maxHits.increment() }, once: false)
    #expect(idMax == Int32.max)

    // Wrapping from Int32.max to 0 must skip live callbacks at 0 and 1.
    let idAfterWrap = registry.registerEntry({ _ in twoHits.increment() }, once: false)
    #expect(idAfterWrap == 2)

    registry.invokeEntry(id0, .empty)
    registry.invokeEntry(id1, .empty)
    registry.invokeEntry(idMax, .empty)
    registry.invokeEntry(idAfterWrap, .empty)

    #expect(zeroHits.value == 1)
    #expect(oneHits.value == 1)
    #expect(maxHits.value == 1)
    #expect(twoHits.value == 1)
    #expect(registry.entryCount == 4)
  }

  @Test func unregisterReleasesClosureOutsideLockToPreventDeinitDeadlock() {
    let registry = CallbackRegistry(initialNextID: 0)
    let secondaryID = registry.registerEntry({ _ in }, once: false)

    final class UnregisterOnDeinit: @unchecked Sendable {
      let registry: CallbackRegistry
      let targetID: Int32

      init(registry: CallbackRegistry, targetID: Int32) {
        self.registry = registry
        self.targetID = targetID
      }

      deinit {
        registry.unregisterEntry(targetID)
      }
    }

    let primaryID: Int32 = {
      let guardObject = UnregisterOnDeinit(registry: registry, targetID: secondaryID)
      return registry.registerEntry({ _ in _ = guardObject }, once: false)
    }()

    #expect(registry.containsEntry(primaryID))
    #expect(registry.containsEntry(secondaryID))

    registry.unregisterEntry(primaryID)

    #expect(!registry.containsEntry(primaryID))
    #expect(!registry.containsEntry(secondaryID))
    #expect(registry.entryCount == 0)
  }
}
