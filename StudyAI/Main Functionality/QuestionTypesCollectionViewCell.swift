//
//  QuestionTypesCollectionViewCell.swift
//  StudyAI
//
//  Created by Anthony Fasano on 3/17/23.
//

import UIKit

class QuestionTypesCollectionViewCell: UICollectionViewCell {
    @IBOutlet weak var stack: UIStackView!
    @IBOutlet weak var label: UILabel!
    @IBOutlet weak var info: UILabel!

    override func awakeFromNib() {
        super.awakeFromNib()
        // The recovered storyboard predates the subtitle outlet. Supply it when
        // loading those cells so opening a generator cannot unwrap a nil label.
        if info == nil {
            let subtitle = UILabel()
            subtitle.textAlignment = .center
            subtitle.numberOfLines = 0
            stack.addArrangedSubview(subtitle)
            info = subtitle
        }
        label.constraints.filter { $0.firstAttribute == .height || $0.firstAttribute == .width }
            .forEach { $0.isActive = false }
        stack.spacing = 8
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        label.adjustsFontForContentSizeCategory = true
        info.adjustsFontForContentSizeCategory = true
    }
}
