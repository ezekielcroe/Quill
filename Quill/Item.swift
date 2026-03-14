//
//  Item.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 14/3/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
