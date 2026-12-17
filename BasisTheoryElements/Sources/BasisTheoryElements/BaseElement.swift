//
//  BaseElement.swift
//
//
//  Created by Brian Gonzalez on 10/26/22.
//

import Foundation
import Combine

public protocol ElementProtocol {
    var subject: PassthroughSubject<ElementEvent, Error> { get set }
    var metadata: ElementMetadata { get }
    func setValue(elementValueReference: ElementValueReference?) -> Void
    func setValueRef(element: TextElementUITextField) -> Void
    var elementId: String { get set }
}

public protocol CardElementProtocol {
    var cardMetadata: CardMetadata { get }
}

public protocol CardNumberElementProtocol {
    var cardTypes: [CardBrandDetails]? { get set }
}

internal protocol InternalElementProtocol {
    var validation: ((_ text: String?) -> Bool)? { get set }
    var inputMask: [Any]? { get set }
    var getElementEvent: ((_ text: String?, _ currentElementEvent: ElementEvent) -> ElementEvent)? { get set }
    var inputTransform: ElementTransform? { get set }
    func getMaskedValue() -> String?
}

public enum ElementValueType: String {
    case int = "int"
    case double = "double"
    case bool = "bool"
    case string = "string"
}

internal protocol ElementReferenceProtocol {
    func getValue() -> String?
    var getValueType: ElementValueType? { get set }
    var isComplete: Bool? { get set }
    var elementId: String { get set }
}

public enum CoBadgedSupport: String, CaseIterable {
    case cartesBancaires = "cartes-bancaires"

    public static func validate(_ values: [String]) throws {
        let validValues = CoBadgedSupport.allCases.map { $0.rawValue }
        let invalidValues = values.filter { !validValues.contains($0) }

        if !invalidValues.isEmpty {
            throw ElementConfigError.invalidCoBadgedSupport(
                message: "Invalid coBadgedSupport values: \(invalidValues.joined(separator: ", ")). " +
                       "Valid values are: \(validValues.joined(separator: ", "))"
            )
        }
    }
}

public enum ElementConfigError: Error, Equatable {
    case invalidMask
    case configNotAllowed
    case cardBrandAlreadyExists
    case invalidCoBadgedSupport(message: String)
}

public class ElementValueReference: ElementReferenceProtocol {
    var elementId: String
    var valueMethod: (() -> String)?
    var getValueType: ElementValueType? = .string
    // True while the source holds a scanned value: public resolution must not
    // disclose it, while request serialization still reads it.
    var isProtected: () -> Bool
    // Completeness follows the source when it can, so a reference kept across a
    // clear fails validation instead of serializing an empty value.
    private var completeness: (() -> Bool?)?
    private var storedComplete: Bool?
    var isComplete: Bool? {
        // A source that is gone can no longer vouch for the value.
        get { completeness.map { $0() ?? false } ?? storedComplete }
        set { storedComplete = newValue }
    }
    
    init(elementId: String = UUID(uuid: UUID_NULL).uuidString, valueMethod: (() -> String)?, isComplete: Bool?, getValueType: ElementValueType? = .string, isProtected: @escaping () -> Bool = { false }, completeness: (() -> Bool?)? = nil) {
        self.valueMethod = valueMethod
        self.storedComplete = isComplete
        self.completeness = completeness
        self.elementId = elementId
        self.getValueType = getValueType
        self.isProtected = isProtected
    }
    
    func getValue() -> String? {
        return valueMethod!()
    }
}
