//
//  CGMateWidgetBundle.swift
//  CGMateWidget
//
//  Created by Blake K on 7/30/26.
//

import WidgetKit
import SwiftUI

@main
struct CGMateWidgetBundle: WidgetBundle {
    var body: some Widget {
        CGMateWidget()
        CGMateTIRWidget()
        CGMateWidgetControl()
        CGMateOpenWidget()
        CGMateSnapWidget()
        CGMateMealPromptWidget()
        CGMateStandByWidget()
        CGMateWidgetLiveActivity()
    }
}
