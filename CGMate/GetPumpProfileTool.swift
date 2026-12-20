//
//  Get.swift
//  CGMate
//
//  Created by Blake K on 7/31/26.
//

import Foundation
import FoundationModels

struct GetPumpProfileTool: Tool {
    let name = "getPumpProfile"
    let description = "Gets the user's pump profile: basal rates, insulin-to-carb ratio, insulin sensitivity factor, and target range."
    
    let appModel: AppModel
    
    @Generable
    struct Arguments {}
    
    func call(arguments: Arguments) async throws -> String {
        return appModel.pumpProfile?.summary ?? "No pump profile data is available. Make sure your pump settings are entered in Nightscout's Profile Editor."
    }
}
