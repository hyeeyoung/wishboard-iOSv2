//
//  ModiftyProfileViewController.swift
//  WishboardV2
//
//  Created by gomin on 9/1/24.
//

import Foundation
import UIKit
import MessageUI
import Combine
import Core
import Moya
import Mantis
import ApplicationLibrary

final class ModifyProfileViewController: UIViewController {
    
    private let modifyProfileView: ModifyProfileView
    private let viewModel = ModifyProfileViewModel()
    private var cancellables = Set<AnyCancellable>()
    public var modifyProfileAction: (() -> Void)?
    
    init(_ currentProfileImgUrl: String?, _ currentNickname: String?) {
        modifyProfileView = ModifyProfileView(currentProfileImgUrl, currentNickname)
        modifyProfileView.viewModel = self.viewModel
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .white
        self.navigationController?.navigationBar.isHidden = true
        
        setupMyPageView()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        self.tabBarController?.tabBar.isHidden = true
    }
    
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        self.view.endEditing(true)
    }
    
    private func setupMyPageView() {
        self.view.addSubview(modifyProfileView)
        modifyProfileView.snp.makeConstraints { make in
            make.top.equalTo(self.view.safeAreaLayoutGuide)
            make.horizontalEdges.bottom.equalToSuperview()
        }
        
        self.addTargets()
    }
    
    private func addTargets() {
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(showAlbum))
        self.modifyProfileView.profileImgView.addGestureRecognizer(tapGesture)
        modifyProfileView.icon.addTarget(self, action: #selector(showAlbum), for: .touchUpInside)
        
        modifyProfileView.completeAction = { [weak self] (image, name) in
            _Concurrency.Task {
                do {
                    self?.modifyProfileView.actionButton.startAnimation()
                    try await self?.viewModel.updateProfile(img: image, name: name)
                    AnalyticsManager.shared.log(.profileEdited)
                    self?.modifyProfileView.actionButton.stopAnimation()

                    self?.navigationController?.popViewController(animated: true)
                    SnackBar.shared.show(type: .modifyProfile)
                    self?.modifyProfileAction?()
                } catch {
                    self?.modifyProfileView.updateLoginButtonState(false)
                    self?.modifyProfileView.actionButton.stopAnimation()
                    
                    if let moyaError = error as? MoyaError, let response = moyaError.response {
                        if response.statusCode == 409 {
                            print("이미 존재하는 닉네임")
                            self?.modifyProfileView.errorMessageLabel.isHidden = false
                        } else {
                            SnackBar.shared.show(type: .errorMessage)
                        }
                    }
                    throw error
                }
            }
        }
        
        modifyProfileView.toolbar.delegate = self
    }
    
    @objc private func showAlbum() {
        self.view.endEditing(true)
        
        let imagePickerController = UIImagePickerController()
        imagePickerController.delegate = self
        imagePickerController.sourceType = .photoLibrary
        imagePickerController.allowsEditing = false
        present(imagePickerController, animated: true, completion: nil)
    }
}

// MARK: - ImagePicker Delegate
extension ModifyProfileViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        guard let selectedImage = info[.originalImage] as? UIImage else {
            picker.dismiss(animated: true, completion: nil)
            return
        }
        
        // 아이템 등록과 똑같이 편집 화면을 한 번 거칩니다.
        picker.dismiss(animated: true) { [weak self] in
            self?.presentCropViewController(with: selectedImage)
        }
    }
    
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: nil)
    }
}

// MARK: - 사진 편집 기능
extension ModifyProfileViewController: CropViewControllerDelegate {
    private func presentCropViewController(with image: UIImage) {
        // 프로필은 원형으로 보이므로 정사각형으로만 자르게 합니다.
        // 비율을 하나로 고정하면 비율 선택 버튼도 숨겨집니다.
        var config = Mantis.Config()
        config.presetFixedRatioType = .alwaysUsingOnePresetFixedRatio(ratio: 1.0)
        
        let cropVC = Mantis.cropViewController(image: image, config: config)
        cropVC.delegate = self
        present(cropVC, animated: true)
    }
    
    func cropViewControllerDidCrop(
        _ cropViewController: CropViewController,
        cropped: UIImage,
        transformation: Transformation,
        cropInfo: CropInfo
    ) {
        dismiss(animated: true)
        applyProfileImage(cropped)
    }
    
    func cropViewControllerDidCancel(_ cropViewController: CropViewController, original: UIImage) {
        dismiss(animated: true)
        // 아이템 등록과 같은 동작입니다. 편집을 취소해도 고른 사진은 그대로 씁니다.
        applyProfileImage(original)
    }
    
    private func applyProfileImage(_ image: UIImage) {
        modifyProfileView.profileImgView.image = image
        viewModel.profileImageChanged = true
        modifyProfileView.updateLoginButtonState()
    }
}

// MARK: - ToolBar Delegate
extension ModifyProfileViewController: ToolBarDelegate {
    func leftNaviItemTap() {
        self.navigationController?.popViewController(animated: true)
    }
}
