//
//  CircularList.swift
//  SwiftTerm
//
//  Created by Miguel de Icaza on 3/25/19.
//  Copyright © 2019 Miguel de Icaza. All rights reserved.
//

import Foundation

enum ArgumentError : Error {
    case invalidArgument(String)
}

class CircularList<T> {
    private var array: [T?]
    private var startIndex: Int
    var count: Int {
        get {
            return _count
        }
        set {
            precondition(newValue <= maxLength)

            if newValue > array.count {
                let start = array.count
                for _ in start..<newValue {
                    array.append (nil)
                }
            }
            _count = newValue
        }
    }
    
    private var _count: Int
    var maxLength: Int {
        didSet {
            if maxLength != oldValue {
                let empty : T? = nil
                var newArray = Array(repeating: empty, count:Int(maxLength))
                let top = min (maxLength, array.count)
                for i in 0..<top {
                    newArray [i] = array [getCyclicIndex(i)]
                }
                startIndex = 0
                array = newArray
                return
            }
        }
    }

    ///
    /// This method is called to fill a slot that might be empty on demand, gets a -1 for a row that
    /// does not exist, or the index requested otherwise
    //
    var makeEmpty: ((_ idx: Int) -> T)? = nil
    
    public init (maxLength: Int)
    {
        array = Array.init(repeating: nil, count: Int(maxLength))
        self.maxLength = maxLength
        self._count = 0
        self.startIndex = 0
    }
    
    private func getCyclicIndex(_ index: Int) -> Int {
        return Int(startIndex + index) % (array.count)
    }
    
    func debugGetCyclicIndex(_ index: Int) -> Int {
        getCyclicIndex(index)
    }
    
    subscript (index: Int) -> T {
        get {
            let idx = getCyclicIndex(index)
            if let p = array [idx] {
                return p
            } else {
                // print ("Making empty for \(index) on type \(String (describing: self))")
                let new = makeEmpty! (idx)
                array [idx] = new
                return new
            }
        }
        set (newValue){
            array [getCyclicIndex(index)] = newValue
      }
    }
    
    func push (_ value: T)
    {
        array [getCyclicIndex(count)] = value
        if count == array.count {
            startIndex = startIndex + 1
            if startIndex == array.count {
                startIndex = 0
            }
        } else {
            count = count + 1
        }
    }

    func recycle ()
    {
        if count != maxLength {
            print ("can only recycle when the buffer is full")
            abort ()
        }
        let index = getCyclicIndex(count)
        startIndex += 1
        startIndex = startIndex % maxLength        
        array [index] = makeEmpty! (-1)
    }
    
    @discardableResult
    func pop () -> T {
        let v = array [getCyclicIndex(count-1)]!
        count = count - 1
        return v
    }
    
    func splice (start: Int, deleteCount: Int, items: [T], change: (Int) -> Void)
    {
        if deleteCount > 0 {
            var i = start
            let limit = count-deleteCount
            while i < limit {
                array [getCyclicIndex(i)] = array [getCyclicIndex(i+deleteCount)]
                change(i)
                i += 1
            }
            count = count - deleteCount
        }
        // add items
        var i = count-1
        let ic = items.count
        while i >= start {
#if DEBUG
            // print("Moving line \(i) to \(i + ic): \(array[getCyclicIndex(i)].debugDescription)")
#endif
            array [getCyclicIndex(i + ic)] = array [getCyclicIndex(i)]
            change(i + ic)
            i -= 1
        }
        for i in 0..<ic {
            change(start + i)
            array [getCyclicIndex(start + i)] = items [i]
        }
        
        // Adjust length as needed
        if Int(count) + ic > array.count {
            let countToTrim = count + items.count - array.count
            startIndex = startIndex + countToTrim
            count = array.count
        } else {
            count = count + items.count
        }
     }
    
    func trimStart (count: Int)
    {
        let c = count > self.count ? self.count : count
        startIndex = startIndex + c
        self.count -= count
    }
    
    func shiftElements (start: Int, count: Int, offset: Int) -> Bool
    {
        func dumpState (_ msg: String) -> Bool {
            print ("Assertion at start=\(start) count=\(count) offset=\(offset): \(msg)")
            return false
        }
        
        if count < 0 {
            return dumpState ("count < 0")
        }
        if start < 0 {
            return dumpState ("start < 0")
        }
        if start >= self.count {
            return dumpState ("start >= self.count")
        }
        if start+offset <= 0 {
            return dumpState ("start+offset <= 0")
        }
//        precondition (count > 0)
//        precondition (start >= 0)
//        precondition (start < self.count)
//        precondition (start+offset > 0)
        if offset > 0 {
            for i in (0..<count).reversed() {
                self [start + i + offset] = self [start + i]
            }
            let expandListBy = start + count + offset - self.count
            if expandListBy > 0 {
                self._count += expandListBy
                while self._count > maxLength {
                    self._count -= 1
                    startIndex += 1
                    // trimmed callback invoke
                }
            }
        } else {
            for i in 0..<count {
                self [start + i + offset] = self [start + i]
            }
        }
        return true
    }
    
    var isFull: Bool {
        get {
            return count == maxLength
        }
    }
}

internal class CircularBufferLineList {
    private let unlimited: Bool
    private let storage: ScrollbackStorage?
    var liveRows = 512 {
        didSet {
            guard let storage, liveRows < oldValue else { return }
            for index in max(0, count - oldValue)..<max(0, count - liveRows) {
                array[getCyclicIndex(index)]?.useScrollbackStorage(storage)
            }
        }
    }
    var storageMetrics: (residentRows: Int, diskBytes: UInt64) {
        (storage.map { $0.residentCount + min(count, liveRows) } ?? count, storage?.diskBytes ?? 0)
    }
    // Counters only: inspecting memory use never loads archived rows or touches
    // their cache/LRU state, even for millions of retained lines.
    var memoryCounts: (rows: Int, resident: Int, indexSlots: Int, cold: Int, cached: Int, disk: UInt64, pagingAvailable: Bool) {
        let cached = storage?.residentCount ?? 0
        return (count, storage == nil ? count : min(count, liveRows) + cached,
                array.capacity, storage == nil ? 0 : max(0, count - liveRows), cached,
                storage?.diskBytes ?? 0, storage?.pagingAvailable ?? true)
    }
    private var array: [BufferLine?]

    private func ensureCapacity(_ needed: Int) {
        guard unlimited, needed > array.count else { return }
        let capacity = max(needed, max(16, array.count * 2))
        var replacement = [BufferLine?](repeating: nil, count: capacity)
        for i in 0..<_count { replacement[i] = array[getCyclicIndex(i)] }
        array = replacement
        startIndex = 0
    }
    private func attach(_ line: BufferLine, at index: Int) {
        guard let storage else { return }
        if index < count - liveRows { line.useScrollbackStorage(storage) }
        else { line.useResidentStorage() }
    }
    private var startIndex: Int
    var count: Int {
        get {
            return _count
        }
        set {
            precondition(newValue <= maxLength)

            ensureCapacity(newValue)
            if newValue > array.count {
                let start = array.count
                for _ in start..<newValue {
                    array.append (nil)
                }
            }
            let oldColdEnd = max(0, _count - liveRows)
            _count = newValue
            let newColdEnd = max(0, _count - liveRows)
            if let storage, newColdEnd > oldColdEnd {
                for index in oldColdEnd..<newColdEnd {
                    array[getCyclicIndex(index)]?.useScrollbackStorage(storage)
                }
            }
        }
    }
    
    public func getArray() -> [BufferLine?] {
        array
    }
    
    public func getStartIndex() -> Int {
        startIndex
    }
    
    private var _count: Int
    var maxLength: Int {
        didSet {
            if !unlimited && maxLength != oldValue {
                let empty : BufferLine? = nil
                var newArray = Array(repeating: empty, count:Int(maxLength))
                let top = min (maxLength, array.count)
                for i in 0..<top {
                    newArray [i] = array [getCyclicIndex(i)]
                }
                startIndex = 0
                array = newArray
                return
            }
        }
    }

    ///
    /// This method is called to fill a slot that might be empty on demand, gets a -1 for a row that
    /// does not exist, or the index requested otherwise
    //
    var makeEmpty: ((_ idx: Int) -> BufferLine)? = nil
    
    public init (maxLength: Int, unlimited: Bool = false)
    {
        self.unlimited = unlimited
        self.storage = unlimited ? ScrollbackStorage() : nil
        array = Array.init(repeating: nil, count: unlimited ? 16 : Int(maxLength))
        self.maxLength = unlimited ? Int.max : maxLength
        self._count = 0
        self.startIndex = 0
    }
    
    /// The private version exists to allow the Swift optimizer to avoid calls to
    /// `swift_beginAccess`
    private func getCyclicIndex(_ index: Int) -> Int {
        return Int(startIndex &+ index) % (array.count)
    }
    
    /// Public version of the same method
    func debugGetCyclicIndex(_ index: Int) -> Int {
        return getCyclicIndex(index)
    }
    
    subscript (index: Int) -> BufferLine {
        get {
            let idx = getCyclicIndex(index)
            if let p = array [idx] {
                attach(p, at: index)
                return p
            } else {
                // print ("Making empty for \(index) on type \(String (describing: self))")
                let new = makeEmpty! (idx)
                attach(new, at: index)
                array [idx] = new
                return new
            }
        }
        set (newValue){
            ensureCapacity(index + 1)
            attach(newValue, at: index)
            array [getCyclicIndex(index)] = newValue
      }
    }
    
    func push (_ value: BufferLine)
    {
        ensureCapacity(count + 1)
        attach(value, at: count)
        array [getCyclicIndex(count)] = value
        if count == array.count {
            startIndex = startIndex + 1
            if startIndex == array.count {
                startIndex = 0
            }
        } else {
            count = count + 1
        }
    }

    func recycle ()
    {
        if count != maxLength {
            print ("can only recycle when the buffer is full")
            abort ()
        }
        let index = getCyclicIndex(count)
        startIndex += 1
        startIndex = startIndex % maxLength
        array[index]?.clear(with: CharData.defaultAttr)
        //array [index] = makeEmpty! (-1)
    }
    
    @discardableResult
    func pop () -> BufferLine {
        let v = array [getCyclicIndex(count-1)]!
        count = count - 1
        return v
    }
    
    func splice (start: Int, deleteCount: Int, items: [BufferLine], change: (Int) -> Void)
    {
        ensureCapacity(count + items.count)
        for (offset, item) in items.enumerated() { attach(item, at: start + offset) }
        if deleteCount > 0 {
            var i = start
            let limit = count-deleteCount
            while i < limit {
                array [getCyclicIndex(i)] = array [getCyclicIndex(i+deleteCount)]
                change(i)
                i += 1
            }
            count = count - deleteCount
        }
        // add items
        var i = count-1
        let ic = items.count
        while i >= start {
#if DEBUG
            // print("Moving line \(i) to \(i + ic): \(array[getCyclicIndex(i)].debugDescription)")
#endif
            array [getCyclicIndex(i + ic)] = array [getCyclicIndex(i)]
            change(i + ic)
            i -= 1
        }
        for i in 0..<ic {
            change(start + i)
            array [getCyclicIndex(start + i)] = items [i]
        }
        
        // Adjust length as needed
        if Int(count) + ic > array.count {
            let countToTrim = count + items.count - array.count
            startIndex = startIndex + countToTrim
            count = array.count
        } else {
            count = count + items.count
        }
     }
    
    func trimStart (count: Int)
    {
        let c = count > self.count ? self.count : count
        startIndex = startIndex + c
        self.count -= c
    }
    
    func shiftElements (start: Int, count: Int, offset: Int) -> Bool
    {
        func dumpState (_ msg: String) -> Bool {
            print ("Assertion at start=\(start) count=\(count) offset=\(offset): \(msg)")
            return false
        }
        
        if count < 0 {
            return dumpState ("count < 0")
        }
        if start < 0 {
            return dumpState ("start < 0")
        }
        if start >= self.count {
            return dumpState ("start >= self.count")
        }
        if start+offset <= 0 {
            return dumpState ("start+offset <= 0")
        }
//        precondition (count > 0)
//        precondition (start >= 0)
//        precondition (start < self.count)
//        precondition (start+offset > 0)
        if offset > 0 {
            for i in (0..<count).reversed() {
                self [start + i + offset] = self [start + i]
            }
            let expandListBy = start + count + offset - self.count
            if expandListBy > 0 {
                if unlimited { self.count += expandListBy }
                else { self._count += expandListBy }
                while self._count > maxLength {
                    self._count -= 1
                    startIndex += 1
                    // trimmed callback invoke
                }
            }
        } else {
            for i in 0..<count {
                self [start + i + offset] = self [start + i]
            }
        }
        return true
    }
    
    var isFull: Bool {
        get {
            return !unlimited && count == maxLength
        }
    }
}

