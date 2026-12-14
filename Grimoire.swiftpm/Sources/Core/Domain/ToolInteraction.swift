import Foundation

enum ToolInteraction {
    static let defaultMenuOpacity = 0.72
    static let minimumMenuOpacity = 0.55
    static func menuOpacity(_ value:Double,reduceTransparency:Bool)->Double {
        guard !reduceTransparency else{return 1}
        guard value.isFinite else{return defaultMenuOpacity}
        return min(1,max(minimumMenuOpacity,value))
    }
    static func recent(_ value:String,in existing:String,limit:Int=12)->String {
        guard value.count==6,UInt32(value,radix:16) != nil,limit>0 else{return existing}
        var list=existing.split(separator:",").map(String.init).filter{$0 != value};list.insert(value,at:0)
        return list.prefix(limit).joined(separator:",")
    }
    static func sidebarCenter(height:Double,panelHeight:Double,fraction:Double)->Double {
        let half=min(max(0,panelHeight/2),max(0,height/2));return half+(max(0,height-2*half))*min(1,max(0,fraction))
    }
    static func movedSidebar(_ fraction:Double,delta:Double)->Double {min(1,max(0,fraction+delta/400))}
}
