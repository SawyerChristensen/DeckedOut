//
//  KitBundle.swift
//  DeckedOut
//
//  Created by Sawyer Christensen on 10/7/26.
//

import Foundation

/// PocketPoker keeps the art its app and extension share in an embedded framework and loads it
/// from `Bundle.kit`. The `Themes/` files and the menu wheel are mirrored from PocketPoker, so
/// DeckedOut, whose art is all in the extension's own catalog, points the same name at that.
extension Bundle {
    static let kit = Bundle.main
}
