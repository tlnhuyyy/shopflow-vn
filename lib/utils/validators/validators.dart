class TValidators {
  static String? validateEmail(String? value) {
    if(value == null || value.isEmpty) {
      return 'Vui lòng nhập email';
    }

    final emailRegExp = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');

    if(!emailRegExp.hasMatch(value)) {
      return 'Địa chỉ email không hợp lệ.';
    }

    return null;

  }

  static String? validatePassword(String value){
    if(value.isEmpty) {
      return 'Vui lòng nhập mật khẩu';
    }

    if(value.length < 6) {
      return 'Mật khẩu cần ít nhất 6 ký tự.';
    }

    if(!value.contains(RegExp(r'[A-Z]'))) {
      return 'Mật khẩu cần ít nhất một chữ in hoa';
    }

    if(!value.contains(RegExp(r'[0-9]'))) {
      return 'Mật khẩu cần ít nhất một ký tự đặc biệt';
    }

    return null;
  }

  static String? validatePhoneNumber(String? value) {
    if(value == null || value.isEmpty) {
      return 'Vui lòng nhập số điện thoại';
    }

    final phoneRegExp = RegExp(r'^\d{10}$');

    if(!phoneRegExp.hasMatch(value)) {
      return 'Số điện thoại phải gồm 10 chữ số';
    }

    return null;
  }
}
