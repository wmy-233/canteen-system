package com.canteen.mapper;

import com.canteen.entity.User;
import com.canteen.vo.UserAdminVO;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;

import java.math.BigDecimal;
import java.util.List;

@Mapper
public interface UserMapper {

    User selectByUsername(String username);

    User selectById(Long id);

    int insert(User user);

    long countAll();

    List<UserAdminVO> selectPage(@Param("keyword") String keyword);

    int updateStatus(@Param("id") Long id, @Param("status") Integer status);

    int deductBalance(@Param("id") Long id, @Param("amount") BigDecimal amount);

    int addBalance(@Param("id") Long id, @Param("amount") BigDecimal amount);

    int updateProfile(@Param("id") Long id, @Param("nickname") String nickname, @Param("phone") String phone);

    int updatePassword(@Param("id") Long id, @Param("password") String password);
}
