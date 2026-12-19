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

    /**
     * 商家承担退款的扣款：余额允许扣成负数（记欠款），保证学生退款不被阻塞。
     * 与学生下单扣款（deductBalance，不允许透支）口径不同，勿混用。
     */
    int charge(@Param("id") Long id, @Param("amount") BigDecimal amount);

    int addBalance(@Param("id") Long id, @Param("amount") BigDecimal amount);

    int updateProfile(@Param("id") Long id, @Param("nickname") String nickname, @Param("phone") String phone);

    int updatePassword(@Param("id") Long id, @Param("password") String password);
}
