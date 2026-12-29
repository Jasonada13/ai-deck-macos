import Foundation
import IOKit.hid

enum ProtocolMK2 {
    static let match = [kIOHIDVendorIDKey:0x0fd9,kIOHIDProductIDKey:0x0080] as CFDictionary
    static func states(_ data: [UInt8], reportID: UInt32) -> [Bool]? {
        guard reportID == 1 else { return nil }
        // Some HID backends pass the report ID separately.
        let start: Int
        if data.starts(with:[1,0,15,0]) || data.starts(with:[1,0,0,0]) { start = 4 }
        else if data.starts(with:[0,15,0]) || data.starts(with:[0,0,0]) { start = 3 }
        else { return nil }
        guard data.count >= start+15 else { return nil }
        let keys = data[start..<(start+15)]
        guard keys.allSatisfy({$0 < 2}) else { return nil }
        return keys.map { $0 != 0 }
    }
    static func chunks(_ data: Data, index: Int) -> [[UInt8]] {
        precondition((0..<15).contains(index))
        return stride(from:0,to:data.count,by:1016).map { offset in
            let n = min(1016,data.count-offset), part = offset/1016
            var packet = [UInt8](repeating:0,count:1024)
            packet[0] = 2
            packet[1] = 7
            packet[2] = UInt8(index)
            packet[3] = offset+n == data.count ? 1 : 0
            packet[4] = UInt8(n&255)
            packet[5] = UInt8(n>>8)
            packet[6] = UInt8(part&255)
            packet[7] = UInt8(part>>8)
            packet.replaceSubrange(8..<(8+n),with:data[offset..<(offset+n)])
            return packet
        }
    }
}

struct Buttons {
    enum Edge: Equatable { case down(Int), up(Int) }
    var previous = [Bool](repeating:false,count:15)
    mutating func handle(_ state: [Bool]) -> [Edge] {
        guard state.count == 15 else { return [] }
        let edges: [Edge] = state.indices.compactMap { i in
            guard state[i] != previous[i] else { return nil }
            return state[i] ? .down(i) : .up(i)
        }
        previous = state
        return edges
    }
}

final class DeckDevice {
    // Measure holds by the two USB report timestamps. A delayed AX response
    // must never turn a short tap into a long press.
    private static let secondsPerTick: Double = {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(base.numer)/Double(base.denom)/1_000_000_000
    }()
    private var manager: IOHIDManager?
    private var current: IOHIDDevice?
    private var buttons = Buttons()
    private var sent = [Int:Data]()
    private(set) var inputReports = 0
    private(set) var completeFrames = 0
    private(set) var failedWrites = 0
    var connected: Bool { current != nil }
    var onConnection: (String)->Void = { _ in }
    var onButton: (Buttons.Edge, TimeInterval)->Void = { _,_ in }
    var onReport: ()->Void = {}
    private func attach(_ dev: IOHIDDevice) {
        guard current == nil else { return }
        current = dev
        buttons = Buttons()
        sent.removeAll()
        onConnection("Stream Deck MK.2")
    }
    private func detach(_ dev: IOHIDDevice) {
        guard current == dev else { return }
        current = nil
        sent.removeAll()
        buttons = Buttons()
        onConnection("Waiting for Stream Deck")
    }
    private func input(_ bytes: [UInt8], id: UInt32, stamp: UInt64) {
        guard connected, let keys = ProtocolMK2.states(bytes,reportID:id) else { return }
        inputReports += 1
        let timestamp = Double(stamp) * Self.secondsPerTick
        for event in buttons.handle(keys) { onButton(event,timestamp) }
        onReport()
    }
    func start() {
        guard manager == nil else { return }
        let m = IOHIDManagerCreate(kCFAllocatorDefault,0)
        manager = m
        let token = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatching(m,ProtocolMK2.match)
        IOHIDManagerRegisterDeviceMatchingCallback(m, { context,result,_,device in
            guard let context, result == kIOReturnSuccess else { return }
            Unmanaged<DeckDevice>.fromOpaque(context).takeUnretainedValue().attach(device)
        },token)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { context,_,_,device in
            guard let context else { return }
            Unmanaged<DeckDevice>.fromOpaque(context).takeUnretainedValue().detach(device)
        },token)
        IOHIDManagerRegisterInputReportWithTimeStampCallback(m, { context,result,_,type,id,bytes,length,stamp in
            guard let context, result == kIOReturnSuccess, type == kIOHIDReportTypeInput, length >= 18 else { return }
            let owner = Unmanaged<DeckDevice>.fromOpaque(context).takeUnretainedValue()
            owner.input(Array(UnsafeBufferPointer(start:bytes,count:min(length,19))),id:id,stamp:stamp)
        },token)
        IOHIDManagerScheduleWithRunLoop(m,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
        let result = IOHIDManagerOpen(m,0)
        if result != kIOReturnSuccess {
            stop(restore:false)
            onConnection("USB unavailable • " + String(UInt32(bitPattern:result),radix:16))
        }
    }
    @discardableResult func send(_ image: Data, index: Int, force: Bool = false) -> Bool {
        guard let dev = current else { return false }
        if !force && sent[index] == image { return true }
        for packet in ProtocolMK2.chunks(image,index:index) {
            let status = IOHIDDeviceSetReport(dev,kIOHIDReportTypeOutput,2,packet,packet.count)
            if status != kIOReturnSuccess {
                failedWrites += 1
                sent[index] = nil
                return false
            }
        }
        sent[index] = image
        completeFrames += 1
        return true
    }
    func stop(restore: Bool = true) {
        guard let m = manager else { return }
        if restore, let dev = current {
            var logo = [UInt8](repeating:0,count:32)
            logo[0] = 3
            logo[1] = 2
            IOHIDDeviceSetReport(dev,kIOHIDReportTypeFeature,3,logo,logo.count)
        }
        IOHIDManagerUnscheduleFromRunLoop(m,CFRunLoopGetMain(),CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerClose(m,0)
        manager = nil
        current = nil
        sent.removeAll()
        buttons = Buttons()
    }
}
